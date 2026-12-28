# The Type-89 "new skeleton" TSF (MechModel style "t89n"), round 3 (docs/tsf_t89_meshy.md): ONE SKINNED
# MESH on a TSF armature, instead of rigid parts cut out of one surface (rounds 1-2 sliced plates and tore
# the edges at every joint). Source: the Developer's Meshy model with Meshy's own part segmentation
# (models-inbox/t89n/Meshy_AI__1013203426_part-segmentation.fbx, 9 closed parts: torso with head and
# pelvis, two hip guards, two legs, two feet, two arms with their shoulder blocks; not in git).
#
#   blender -b --python tools/blender/t89n_skin_build.py -- SEG.fbx OUT_DIR [--work=DIR] [--stage=all|reduce|rig]
#   (OUT_DIR: assets/tsf/t89n; --work: where the reduced .blend is cached between stages)
#
# reduce: the FBX into game space (x 155: 18.6 m; front +Y, the machine's right +X), the hands cut off at
#         the wrists (the rifle carries the TSF's hand, as on every TSF) and capped, then each part decimated
#         on its own (they are closed shells: no seams to tear) to a share of T89N_TRIS by its area,
#         sharp creases kept. Mid and far LODs from the same parts.
# rig:    the joints (J, fitted to this model), one bone per MechModel pivot (+ the shoulder blocks and the
#         hip guards); every face's bone by where it sits (planes across the joints), then made RIGID PER
#         PLATE: the surface split at its creases into plates, and a plate gets weight 1 on the bone that
#         holds most of it, so no plate bends or tears. Only the plates that run across a joint (the
#         undersuit at the knees, elbows, hips and waist) keep a smooth blend over a short band.
#         Livery roles per plate; the export: assets/tsf/t89n/t89n_skin.glb (the near, mid and far meshes
#         on the armature) and rig.json (the joints and the bone frames: MechModel.RIG_T89N).
import bpy, bmesh, sys, os, json, math
from mathutils import Vector, Matrix
import numpy as np

a = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT = a[0], a[1]
WORK = next((x[7:] for x in a if x.startswith("--work=")), OUT)
STAGE = next((x[8:] for x in a if x.startswith("--stage=")), "all")
os.makedirs(OUT, exist_ok=True)
os.makedirs(WORK, exist_ok=True)
REDUCED = os.path.join(WORK, "t89n_reduced.blend")

S = 155.0  # game metres per FBX unit: 0.12 -> 18.6 m tall
TOTAL = int(os.environ.get("T89N_TRIS", "22000"))
MID = int(os.environ.get("T89N_MID", "5000"))
FAR = int(os.environ.get("T89N_FAR", "2200"))

# Meshy's parts (FBX object -> name). The machine's right is +X here (Godot: +X, facing -Z).
PARTS = {"model_part3": "torso", "model_part8": "guard_r", "model_part4": "guard_l", "model_part2": "leg_r",
         "model_part5": "leg_l", "model_part1": "foot_r", "model_part7": "foot_l", "model_part0": "arm_r",
         "model_part6": "arm_l"}

# --- The joints (game space, Blender axes: x the machine's right, y its front, z up; metres), right side.
J = {
    "hips": Vector((0.0, -0.6, 11.9)),
    "waist": Vector((0.0, -0.4, 13.1)),
    "neck": Vector((0.0, -0.5, 16.6)),
    "hipj": Vector((1.75, -0.6, 11.4)),
    "knee": Vector((3.26, -0.6, 6.8)),  # (round 3b: in the knee block, under its seam with the thigh; thigh ~ shin)
    "ankle": Vector((4.8, -0.5, 2.1)),  # (in the foot's collar, under the ankle ball: a low ankle, the foot's heel and toe close under it)
    "shoulder": Vector((3.2, -0.85, 16.3)),
    "elbow": Vector((4.4, -0.9, 13.7)),
    "wrist": Vector((6.0, -0.45, 10.45)),
}
WRIST_CUT = 0.05  # m past the wrist joint (along the forearm): the hand goes
# Per part kind: the remesh (sharp: octree depth; voxel: size in m) and the near mesh's triangles.
REMESH = {"torso": ("sharp", 8), "arm": ("sharp", 8), "leg": ("sharp", 8), "guard": ("sharp", 7), "foot": ("voxel", 0.035)}
BUDGET = {k: int(v * TOTAL / 22000) for k, v in {"torso": 5200, "arm": 3100, "leg": 3000, "guard": 700, "foot": 1800}.items()}


GUARD_Z0 = float(os.environ.get("T89N_GUARD_Z0", "8.1"))  # the shin guard's plate: above the knee's seam (m) ...


def guard_squash(v):
    """... and ahead of the thigh's own surface (Blender y, front +; slices of the raw leg: the thigh's front at
    y 0.5-0.58 below 9.3 m, 0.36-0.47 above; the plate stood off it to y 1.8, and its inner face ran just
    ahead of it, so the line is a little inside the thigh: the remesh closes the shallow cut). None for a
    vertex that isn't the plate's; else (SHIN_GUARD_MODE=press only) its y pressed into a thin flush panel."""
    if v.z <= GUARD_Z0:
        return None
    edge = float(os.environ.get("T89N_GUARD_EDGE", "0.42")) if v.z < 9.3 else float(os.environ.get("T89N_GUARD_EDGE_HI", "0.33"))
    return edge + 0.06 * min((v.y - edge) / 1.0, 1.0) if v.y > edge else None  # (a thin flush panel: it covers the thigh's rough front under it)


def mirror(v):
    return Vector((-v.x, v.y, v.z))


def side_j(name, sd):
    return J[name] if sd == "r" else mirror(J[name])


def log(*x):
    print("P", *x, flush=True)


# ------------------------------------------------------------------------------------------------
def stage_reduce():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=SRC)
    M = Matrix.Rotation(math.pi, 4, 'Z') @ Matrix.Scale(S, 4)
    objs = {}
    for o in list(bpy.data.objects):
        if o.type != 'MESH':
            bpy.data.objects.remove(o)
            continue
        o.data.transform(o.matrix_world)
        o.data.transform(M)
        o.matrix_world = Matrix()
        o.name = PARTS[o.name]
        o.data.name = o.name
        objs[o.name] = o
    # The hands: a plane cut just past the wrist, square to the forearm; the hole capped.
    for sd in "lr":
        o = objs["arm_" + sd]
        bm = bmesh.new()
        bm.from_mesh(o.data)
        d = (side_j("wrist", sd) - side_j("elbow", sd)).normalized()
        p = side_j("wrist", sd) + d * WRIST_CUT
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        r = bmesh.ops.bisect_plane(bm, geom=geom, plane_co=p, plane_no=d, clear_outer=True)
        cut = [e for e in r["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
        bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary], sides=0)
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        bm.to_mesh(o.data)
        bm.free()
        log("hand cut", sd, "cut edges", len(cut))
    # The shin guard's tall plate that stood up from the knee in front of the thigh (the Developer, 2026-10-14:
    # "ditch the shin guard thing that comes up above the knee toward the thigh ... can always re-add later"):
    # every face touching it (guard_squash: above the knee's seam, ahead of the thigh) is deleted and the
    # hole left open: the part's sharp remesh closes it into the thigh's front (a cap filled in by hand came
    # out as a wedge the plate's shape, and pressing it flat left a fin). SHIN_GUARD=1 keeps it.
    if os.environ.get("SHIN_GUARD", "0") != "1":
        for sd in "lr":
            o = objs["leg_" + sd]
            bm = bmesh.new()
            bm.from_mesh(o.data)
            n_ = 0
            if os.environ.get("SHIN_GUARD_MODE", "delete") == "delete":  # (left open: the remesh closes the hole; "press": a thin flush panel instead)
                drop = [f for f in bm.faces if any(guard_squash(v.co) is not None for v in f.verts)]
                bmesh.ops.delete(bm, geom=drop, context='FACES')
                n_ = len(drop)
            else:
                for v in bm.verts:
                    y = guard_squash(v.co)
                    if y is not None:
                        v.co.y = y
                        n_ += 1
            bm.to_mesh(o.data)
            bm.free()
            log("shin guard plate pressed into the thigh", sd, "vertices", n_)
    # Meshy's surface is noisy and dense with sculpted greebles (the Developer: "less sculpted detail is
    # fine"): a straight quadric decimation of it to ~1% came out lumpy. So each part is first rebuilt on a
    # grid (the remesh): SHARP (octree) keeps the flat plates flat and their edges hard (torso, arms,
    # legs, guards); the feet are a tangle of small pieces that the sharp remesh shatters, so they get a
    # fine VOXEL remesh (fills the slots and gaps under the strap). Then quadric decimation of that clean
    # surface to the part's budget. The mid and far LODs are decimated from the near mesh.
    for n, o in objs.items():
        key = n.split("_")[0]
        mode, arg = REMESH[key]
        mod = o.modifiers.new("rm", 'REMESH')
        if mode == "sharp":
            mod.mode = 'SHARP'
            mod.octree_depth = arg
            mod.sharpness = 1.0
            mod.use_remove_disconnected = True
            mod.threshold = 0.05
        else:
            mod.mode = 'VOXEL'
            mod.voxel_size = arg
            mod.adaptivity = 0.0
        orig = o.data
        o.data = orig.copy()  # (the raw mesh is kept for the sheets: the copy is remeshed)
        bpy.context.view_layer.objects.active = o
        raw = o.copy()
        raw.data = orig
        raw.modifiers.clear()
        bpy.context.scene.collection.objects.link(raw)
        bpy.ops.object.modifier_apply(modifier="rm")
        raw.name = n + ".raw"
        o.name = n + ".near"
        o.data.name = o.name
        log("remesh", n, len(o.data.polygons), "non-manifold edges after the weld", triangulate(o.data))
        # The LODs: a coarser VOXEL remesh of the raw part each (the octree's non-manifold pinches stop a
        # quadric decimation well short of a LOD's budget; a voxel surface is manifold), then decimated.
        for lvl, k, vs in (("mid", MID / TOTAL, 0.07), ("far", FAR / TOTAL, 0.14)):
            c = raw.copy()
            c.data = raw.data.copy()
            c.name = n + "." + lvl
            c.data.name = c.name
            bpy.context.scene.collection.objects.link(c)
            m2 = c.modifiers.new("rm", 'REMESH')
            m2.mode = 'VOXEL'
            m2.voxel_size = vs
            bpy.context.view_layer.objects.active = c
            bpy.ops.object.modifier_apply(modifier="rm")
            triangulate(c.data)
            decimate(c, max(int(BUDGET[key] * k), 40))
            log("reduce", lvl, n, "tris", len(c.data.polygons))
        decimate(o, BUDGET[key])
        log("reduce near", n, "tris", len(o.data.polygons))
    bpy.ops.wm.save_as_mainfile(filepath=REDUCED)


def triangulate(me):
    """Triangulated and cleaned: welded (the octree remesh leaves coincident vertices: non-manifold edges a
    quadric decimation will not collapse), loose specks (under SPECK faces) dropped."""
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.004)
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


SPECK = 60


def decimate(o, target):
    mod = o.modifiers.new("dec", 'DECIMATE')
    mod.decimate_type = 'COLLAPSE'
    mod.ratio = min(1.0, target / max(len(o.data.polygons), 1))
    mod.use_collapse_triangulate = True
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.modifier_apply(modifier="dec")


# ------------------------------------------------------------------------------------------------
# The skeleton: one bone per MechModel pivot that moves armour, plus the shoulder blocks (level on the
# torso, as round 2) and the hip guards (they swing a little with the thighs, so a thigh swung forward
# doesn't go through its guard). Godot drives every bone from its pivot (scripts/mech_t89n.gd).
GUARD = Vector((1.85, -0.4, 13.1))  # the hip guard's hinge (right; its top, inboard)
BLOCK_Z = 15.05  # the shoulder block's underside: above it (off the upper arm's tube) is the block
ARM_R = 0.85  # m: the upper arm's tube round the shoulder-elbow line (inside the block it is still the arm)
BAND = {"waist": 0.35, "knee": 0.2, "elbow": 0.3}
# The knee's plate seam (round 3b): the thigh's plates above it, the shin's below (the knee block in front, its
# seam at 8.1 m; the calf behind, tucked under the thigh's back plate up to 9.45 m), whole; a short blend only
# across the seam itself. The hinge (J["knee"]) sits in the knee block, below the seam.
SEAM_FRONT = 8.1
SEAM_BACK = 9.45  # half the smooth blend across a joint (m)
SEAM_DEG = float(os.environ.get("T89N_SEAM", "35"))  # creases sharper than this bound the plates
RIGID_K = float(os.environ.get("T89N_RIGID", "0.72"))  # a plate this much on one bone is rigid on it
SHARP_DEG = float(os.environ.get("T89N_SHARP", "40"))  # shading: sharp edges past this
ROLE_KEYS = ["lt", "lo", "dk", "fr", "red", "glow"]  # (scripts/mech_t89n.gd)
LOWER = ("hips", "guard", "leg", "shin", "foot")  # the two-tone's lower armour
FRAME_AO = float(os.environ.get("T89N_FRAME_AO", "0.25"))  # a plate this occluded (mean) is frame (dark)
DETAIL = int(os.environ.get("T89N_DETAIL", "0"))  # the detail map's size (0: none; EXPERIMENTAL, off: the remeshed surface's UVs pack into thousands of slivers and the bake misses much of it)
UV_ANGLE = float(os.environ.get("T89N_UV_ANGLE", "85"))  # the detail UVs: faces within this of each other share an island
AO_BAKE = float(os.environ.get("T89N_AO_BAKE", "0.8"))  # m: the detail bake's occlusion reach
AO_DIST = float(os.environ.get("T89N_AO_DIST", "1.2"))  # m: the AO rays (local crevices, not the next limb)
Zv = Vector((0, 0, 1))
Yv = Vector((0, 1, 0))


def sj(name, sd):
    return side_j(name, sd) if name in J else (GUARD if sd == "r" else mirror(GUARD))


def bones():
    """name -> (head, tail): the limb bones run joint to joint, the rest point up."""
    B = {"hips": (J["hips"], J["hips"] + Zv * 0.8), "torso": (J["waist"], J["neck"]), "head": (J["neck"], J["neck"] + Zv)}
    for sd in "lr":
        B["block_" + sd] = (sj("shoulder", sd), sj("shoulder", sd) + Zv)
        B["arm_" + sd] = (sj("shoulder", sd), sj("elbow", sd))
        B["fore_" + sd] = (sj("elbow", sd), sj("wrist", sd))
        B["guard_" + sd] = (sj("guard", sd), sj("guard", sd) + Zv)
        B["leg_" + sd] = (sj("hipj", sd), sj("knee", sd))
        B["shin_" + sd] = (sj("knee", sd), sj("ankle", sd))
        B["foot_" + sd] = (sj("ankle", sd), sj("ankle", sd) + Yv)
    return B


def smooth01(x):
    x = min(max(x, 0.0), 1.0)
    return x * x * (3 - 2 * x)


def rule(part, c):
    """A point's bones by where it sits on its Meshy part: (parent, child, t) with t the child's share,
    smooth across the joint's band (0 or 1 away from it)."""
    sd = part[-1]
    if part == "torso":
        if c.z > J["neck"].z and abs(c.x) < 1.05:
            return "head", "head", 0.0
        return "hips", "torso", smooth01((c.z - J["waist"].z) / (2 * BAND["waist"]) + 0.5)
    if part.startswith("guard") or part.startswith("foot"):
        return part, part, 0.0
    if part.startswith("leg"):
        k, h, an = sj("knee", sd), sj("hipj", sd), sj("ankle", sd)
        n = ((h - k).normalized() + (k - an).normalized()).normalized()  # up the leg, square to the knee
        f = (Yv - n * n.dot(Yv)).normalized()  # forward, square to the leg
        off = (c - k).dot(f)
        seam = SEAM_FRONT + (SEAM_BACK - SEAM_FRONT) * smooth01((0.3 - off) / 0.75)  # (ahead of 0.3 m: the front seam; behind -0.45: the calf's)
        return "leg_" + sd, "shin_" + sd, smooth01((seam - c.z) / (2 * BAND["knee"]) + 0.5)
    # the arm with its shoulder block
    s, e, w = sj("shoulder", sd), sj("elbow", sd), sj("wrist", sd)
    ax = (e - s).normalized()
    along = (c - s).dot(ax)
    off = (c - (s + ax * along)).length
    if c.z > BLOCK_Z and (off > ARM_R or c.z > s.z + 0.3):
        return "block_" + sd, "block_" + sd, 0.0
    n = ((s - e).normalized() + (e - w).normalized()).normalized()
    return "arm_" + sd, "fore_" + sd, smooth01(-(c - e).dot(n) / (2 * BAND["elbow"]) + 0.5)


def hemisphere(n=32):
    """Cosine-weighted directions about +Z (a fixed spiral: the same AO every build)."""
    out = []
    ga = math.pi * (3 - math.sqrt(5))
    for i in range(n):
        r = math.sqrt((i + 0.5) / n)
        t = i * ga
        out.append(Vector((r * math.cos(t), r * math.sin(t), math.sqrt(max(0.0, 1 - r * r)))))
    return out


def stage_rig():
    from mathutils.bvhtree import BVHTree
    bpy.ops.wm.open_mainfile(filepath=REDUCED)
    scn = bpy.context.scene
    names = sorted(set(PARTS.values()))
    # --- the armature (flat: Godot sets every bone's pose itself)
    arm_data = bpy.data.armatures.new("t89n_rig")
    arm = bpy.data.objects.new("t89n_rig", arm_data)
    scn.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode='EDIT')
    for bn, (hd, tl) in bones().items():
        eb = arm_data.edit_bones.new(bn)
        eb.head = hd
        eb.tail = tl
    bpy.ops.object.mode_set(mode='OBJECT')
    hemi = hemisphere()
    stats = {}
    near_obj = None
    for lvl in ("near", "mid", "far"):
        # One object per level: the parts joined (each face remembers its part).
        objs = []
        for n in names:
            o = bpy.data.objects[n + "." + lvl]
            me = o.data
            at = me.attributes.new("part", 'INT', 'FACE')
            at.data.foreach_set("value", [names.index(n)] * len(me.polygons))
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
        if lvl == "near" and DETAIL:
            # The detail map's UVs (the first UV set: Godot's UV; the roles go second, UV2).
            me.uv_layers.new(name="detail")
            bpy.ops.object.mode_set(mode='EDIT')
            bpy.ops.mesh.select_all(action='SELECT')
            bpy.ops.uv.smart_project(angle_limit=math.radians(UV_ANGLE), island_margin=0.0015, area_weight=0.0, scale_to_bounds=False)
            bpy.ops.object.mode_set(mode='OBJECT')
        bm = bmesh.new()
        bm.from_mesh(me)
        bm.faces.ensure_lookup_table()
        bm.verts.ensure_lookup_table()
        pl = bm.faces.layers.int.get("part")
        fpart = [names[f[pl]] for f in bm.faces]
        # A face a rule puts wholly on one bone (the calf, the thigh's front plate, the head, a block...)
        # only joins a plate of faces the same rule puts there: a plate never runs across such a line.
        fkey = []
        for f in bm.faces:
            p_, c_, t = rule(fpart[f.index], f.calc_center_median())
            if p_ == c_:
                fkey.append(p_)
            elif fpart[f.index].startswith("leg") and (t < 0.02 or t > 0.98):
                fkey.append(c_ if t > 0.5 else p_)  # (the leg's plates stop at the knee's seam band: none runs across it)
            else:
                fkey.append("")
        # --- Plates: the surface split at its creases (within a part).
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
                    if len(e.link_faces) != 2:
                        continue
                    h = e.link_faces[0] if e.link_faces[1] == g else e.link_faces[1]
                    if patch[h.index] < 0 and fpart[h.index] == fpart[g.index] and fkey[h.index] == fkey[g.index] and g.normal.dot(h.normal) > cos_seam:
                        patch[h.index] = np_
                        st.append(h)
            np_ += 1
        # Each face's bone by its centre; each plate's share per bone (by area).
        share = [dict() for _ in range(np_)]
        parea = [0.0] * np_
        for f in bm.faces:
            p_, c_, t = rule(fpart[f.index], f.calc_center_median())
            a_ = f.calc_area()
            b = c_ if t >= 0.5 else p_
            share[patch[f.index]][b] = share[patch[f.index]].get(b, 0.0) + a_
            parea[patch[f.index]] += a_
        rigid = [None] * np_
        for i in range(np_):
            if parea[i] <= 0:
                continue
            b, w = max(share[i].items(), key=lambda kv: kv[1])
            if w / parea[i] >= RIGID_K:
                rigid[i] = b
        # Vertex weights: a vertex on any rigid plate goes wholly with the biggest such plate; the rest
        # (the undersuit across a joint) blend smoothly by where they sit.
        vw = []
        for v in bm.verts:
            best = None
            ba = -1.0
            for f in v.link_faces:
                pi = patch[f.index]
                if rigid[pi] is not None and parea[pi] > ba:
                    best, ba = rigid[pi], parea[pi]
            if best is not None:
                vw.append({best: 1.0})
            else:
                f0 = v.link_faces[0]
                p_, c_, t = rule(fpart[f0.index], v.co)
                vw.append({p_: 1.0 - t, c_: t} if p_ != c_ else {p_: 1.0})
        nr = sum(1 for r in rigid if r is not None)
        # --- AO per vertex (rays against the whole machine): the shade, and which plates are frame.
        bvh = BVHTree.FromBMesh(bm)
        ao = []
        for v in bm.verts:
            nn = v.normal
            if nn.length < 0.5:
                ao.append(1.0)
                continue
            q = nn.to_track_quat('Z', 'Y')
            o_ = v.co + nn * 0.05
            hit = 0
            for d in hemi:
                if bvh.ray_cast(o_, q @ d, AO_DIST)[0] is not None:
                    hit += 1
            ao.append(1.0 - hit / len(hemi))
        # Roles per plate (per face corner in the UVs, so a plate's colour stops at its crease).
        pao = [0.0] * np_
        for f in bm.faces:
            pao[patch[f.index]] += sum(ao[v.index] for v in f.verts) / len(f.verts) * f.calc_area()
        prole = []
        for i in range(np_):
            m_ao = pao[i] / parea[i] if parea[i] > 0 else 1.0
            bn = rigid[i] or max(share[i].items(), key=lambda kv: kv[1])[0] if share[i] else "torso"
            if m_ao < FRAME_AO:
                prole.append(3)  # fr
            else:
                prole.append(1 if bn.split("_")[0] in LOWER else 0)
        log("ao", lvl, "mean %.2f" % (sum(ao) / len(ao)), "roles", {ROLE_KEYS[r]: prole.count(r) for r in set(prole)})
        uvl = bm.loops.layers.uv.new("roles")
        for f in bm.faces:
            r = prole[patch[f.index]]
            for lp in f.loops:
                sh = 0.65 + 0.35 * ao[lp.vert.index]
                if lvl == "near" and DETAIL:
                    sh = 0.85 + 0.15 * ao[lp.vert.index]  # (the detail map carries the near mesh's occlusion)
                lp[uvl].uv = (r + 0.5, sh)  # (glTF flips v: Godot reads 1 - shade)
        bm.to_mesh(me)
        bm.free()
        # vertex groups
        for bn in bones():
            ob.vertex_groups.new(name=bn)
        for i, w in enumerate(vw):
            for bn, x in w.items():
                if x > 0.001:
                    ob.vertex_groups[bn].add([i], x, 'REPLACE')
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
        me.set_sharp_from_angle(angle=math.radians(SHARP_DEG))
        mod = ob.modifiers.new("arm", 'ARMATURE')
        mod.object = arm
        ob.parent = arm
        stats[lvl] = (len(me.polygons), np_, nr)
        log("rig", lvl, "tris", len(me.polygons), "plates", np_, "rigid", nr)
    if DETAIL:
        bake_detail(bpy.data.objects["t89n_near"], [bpy.data.objects[n + ".raw"] for n in names])
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(WORK, "t89n_rigged.blend"))
    # --- export
    bpy.ops.object.select_all(action='DESELECT')
    arm.select_set(True)
    for lvl in ("near", "mid", "far"):
        bpy.data.objects["t89n_" + lvl].select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "t89n_skin.glb"), export_format="GLB", use_selection=True,
                              export_yup=True, export_materials="NONE", export_normals=True, export_texcoords=True,
                              export_apply=False, export_skins=True, export_animations=False, export_def_bones=False)
    # --- the joints for Godot (its axes: x right, y up, z back = Blender (x, z, -y))
    g = lambda v: [round(v.x, 4), round(v.z, 4), round(-v.y, 4)]
    js = {k: g(v) for k, v in J.items()}
    js["guard"] = g(GUARD)
    with open(os.path.join(OUT, "rig.json"), "w") as fh:
        json.dump({"joints": js, "tris": {k: v[0] for k, v in stats.items()}}, fh, indent=1)
    log("joints", json.dumps(js))


def bake_detail(ob, raws):
    """The detail map (assets/tsf/t89n/t89n_detail.png): Meshy's own surface (the raw parts, 1.75M
    triangles) baked onto the near mesh as ambient occlusion (Cycles, selected to active): its panel lines,
    grooves and crevices. Stored as the armour shader's grey multiplier (shaders/mech.gdshader use_detail:
    col *= pow(2 tex, 1.8); 0.5 = unchanged), read through the near mesh's first UVs."""
    scn = bpy.context.scene
    scn.render.engine = 'CYCLES'
    try:
        prefs = bpy.context.preferences.addons['cycles'].preferences
        for dev in ("OPTIX", "CUDA"):
            try:
                prefs.compute_device_type = dev
                prefs.get_devices()
                if any(d.type == dev for d in prefs.devices):
                    for d in prefs.devices:
                        d.use = d.type == dev
                    scn.cycles.device = 'GPU'
                    break
            except TypeError:
                continue
    except Exception as e:  # (no GPU: the CPU, slower)
        log("bake on the CPU", e)
    scn.cycles.samples = 96
    scn.world = scn.world or bpy.data.worlds.new("w")
    scn.world.light_settings.distance = AO_BAKE
    img = bpy.data.images.new("t89n_detail", DETAIL, DETAIL, alpha=False, float_buffer=True)
    mat = bpy.data.materials.new("t89n_bake")
    mat.use_nodes = True
    node = mat.node_tree.nodes.new('ShaderNodeTexImage')
    node.image = img
    mat.node_tree.nodes.active = node
    ob.data.materials.append(mat)
    ob.data.uv_layers.active = ob.data.uv_layers["detail"]
    bpy.ops.object.select_all(action='DESELECT')
    for r in raws:
        r.hide_render = False
        r.hide_set(False)
        r.select_set(True)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    for k in ("visible_diffuse", "visible_glossy", "visible_transmission", "visible_volume_scatter", "visible_shadow"):
        setattr(ob, k, False)  # (the low mesh lies on the high surface: its own rays would occlude every point)
    import time
    t0 = time.time()
    bpy.ops.object.bake(type='AO', use_selected_to_active=True, cage_extrusion=0.08, max_ray_distance=0.3, margin=6,
                        target='IMAGE_TEXTURES')
    log("detail bake %d px, %.0f s on %s" % (DETAIL, time.time() - t0, scn.cycles.device))
    img.filepath_raw = os.path.abspath(os.path.join(WORK, "t89n_bake_ao.png"))
    img.file_format = 'PNG'
    img.save()
    px = np.array(img.pixels[:], dtype=np.float32).reshape(DETAIL, DETAIL, 4)[:, :, 0]
    used = px[px > 0.02]
    log("detail AO: used %.0f%%, percentiles 5/25/50/75/95: %s" % (100.0 * used.size / px.size, np.percentile(used, [5, 25, 50, 75, 95]).round(2)))
    mult = np.clip(0.42 + 0.62 * px, 0.45, 1.04)  # open plates ~1, the grooves and the crevices down to ~0.5
    v = np.clip(0.5 * mult ** (1.0 / 1.8), 0, 1)
    out = bpy.data.images.new("t89n_detail_out", DETAIL, DETAIL, alpha=False)
    rgba = np.ones((DETAIL, DETAIL, 4), dtype=np.float32)
    rgba[:, :, 0] = rgba[:, :, 1] = rgba[:, :, 2] = v
    out.pixels.foreach_set(rgba.ravel())
    out.filepath_raw = os.path.abspath(os.path.join(OUT, "t89n_detail.png"))
    out.file_format = 'PNG'
    out.colorspace_settings.name = 'Non-Color'
    out.save()
    ob.data.materials.clear()
    log("detail map: mean multiplier %.2f" % float(mult.mean()))


if STAGE in ("all", "reduce"):
    stage_reduce()
if STAGE in ("all", "rig"):
    stage_rig()
