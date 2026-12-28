"""Kagari's Meshy model (kagari_crimson.glb) on the Quaternius skeleton, so the Universal Animation Library plays on her
(2026-10-27, the Developer: "try to match her to the quaternius skeleton then test a simple walk anim").

  1. She is scaled up to the pack's size (her hip joint at the female base body's), as the animations' hip heights expect.
  2. Decimated (collapse) to about TRIS.
  3. The pack's skeleton (Superhero_Female_FullBody.gltf) is bent onto her: each bone is ROTATED (never re-rolled) and
     stretched so its head and tail land on her joints (JOINTS, read off front/side renders of her in her 1.10 m frame);
     bones without a target (fingers, ball/toe leaves) ride along with their parent. Rotating rather than re-rolling
     keeps every bone's axes, so the pack's animations (absolute bone rotations) bend her the same way. The trunk
     (KEEP_DIR) is only moved and stretched, never turned.
  4. Automatic weights; above the neck goes wholly to Head (the bob swings with it), the fingers to their hand.

    blender -b -P tools/blender/kagari_meshy_rig.py -- <kagari_crimson.glb> <out.glb> [<out.blend> [<joints.json>]]
  (any pilot made from the master sheet, docs/art/pilots/PILOT_MODEL_PIPELINE.md: Kagari's JOINTS, overridden per pilot)
"""
import sys
import bmesh
import bpy
from mathutils import Matrix, Vector

UBC = "assets/quaternius/ubc/characters/Superhero_Female_FullBody.gltf"
TRIS = 30000  # (--tris=N overrides: a head figure is rigged at full detail, only its head kept, decimated after)
NECK_Z = 0.855         # (her 1.10 m frame) above this: the head and the bob
HIP_Z = 0.593          # her hip joint
S = 0.944 / HIP_Z      # up to the pack's size: the base body's thigh head is 0.944 m up

# her joints, 1.10 m frame (x = her left, y = back, z = up); _l given, _r mirrored
JOINTS = {
    "pelvis": ((0.0, 0.0, 0.575), (0.0, -0.005, 0.64)),
    "thigh_l": ((0.065, 0.0, HIP_Z), (0.07, 0.02, 0.33)),
    "calf_l": ((0.07, 0.02, 0.33), (0.112, 0.02, 0.095)),
    "foot_l": ((0.112, 0.02, 0.095), (0.115, -0.065, 0.03)),
    "ball_l": ((0.115, -0.065, 0.03), (0.117, -0.11, 0.03)),
    "spine_01": ((0.0, -0.005, 0.64), (0.0, -0.008, 0.69)),
    "spine_02": ((0.0, -0.008, 0.69), (0.0, -0.01, 0.74)),
    "spine_03": ((0.0, -0.01, 0.74), (0.0, 0.0, 0.805)),
    "neck_01": ((0.0, 0.0, 0.81), (0.0, 0.0, 0.862)),
    "Head": ((0.0, 0.0, 0.862), (0.0, 0.0, 0.96)),
    "clavicle_l": ((0.015, -0.01, 0.80), (0.09, 0.01, 0.795)),
    "upperarm_l": ((0.09, 0.01, 0.795), (0.147, 0.02, 0.654)),
    "lowerarm_l": ((0.147, 0.02, 0.654), (0.175, 0.0, 0.52)),
    "hand_l": ((0.175, 0.0, 0.52), (0.182, -0.005, 0.495)),
}
# the trunk keeps the pack's own bone angles (only moved and stretched onto her): an animation sets every bone's angle
# outright, so a trunk bent to her straighter stance would be bent back by the animation, the head tipping forward
KEEP_DIR = {"pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "Head"}
args = sys.argv[sys.argv.index("--") + 1:]
args = [a for a in args if a != "--keep-weights"]
for a in [a for a in args if a.startswith("--tris=")]:
    TRIS = int(a[7:])
    args.remove(a)
# another pilot off the same master sheet: her own joints where they differ, as JSON {"bone_l": [[head], [tail]], ...}
# (in the same 1.10 m frame; _l only, mirrored like these), the 4th argument
if len(args) > 3:
    import json
    for k, v in json.load(open(args[3])).items():
        if k == "hip_z":  # (a pilot of other proportions, set 3: her hip joint sets the scale up to the pack)
            HIP_Z, S = v, 0.944 / v
        elif k == "neck_z":
            NECK_Z = v
        else:
            JOINTS[k] = (tuple(v[0]), tuple(v[1]))
for k in list(JOINTS):
    if k.endswith("_l"):
        h, t = JOINTS[k]
        JOINTS[k[:-2] + "_r"] = ((-h[0], h[1], h[2]), (-t[0], t[1], t[2]))

src, out = args[0], args[1]
bpy.ops.wm.read_factory_settings(use_empty=True)

# --- her mesh, scaled up, decimated
if src.lower().endswith(".blend"):  # (vroid_to_pilot.py's mesh with its own named skin weights)
    with bpy.data.libraries.load(src) as (fr, to):
        to.objects = fr.objects
    for o in to.objects:
        if o is not None:
            bpy.context.scene.collection.objects.link(o)
else:
    bpy.ops.import_scene.gltf(filepath=src)
body = [o for o in bpy.context.scene.objects if o.type == "MESH"]
for o in body:
    o.select_set(True)
bpy.context.view_layer.objects.active = body[0]
if len(body) > 1:
    bpy.ops.object.join()
body = bpy.context.view_layer.objects.active
mw = body.matrix_world.copy()
body.parent = None
body.data.transform(mw)
body.matrix_world = Matrix.Identity(4)
for o in list(bpy.context.scene.objects):
    if o != body:
        bpy.data.objects.remove(o, do_unlink=True)
# A Meshy REMESH export (e.g. 20k) looks smooth only by its custom normals and its baked normal map, which welding
# or decimating breaks (the medium head came out lumpy, 2026-10-27). So the mesh is left exactly as made unless it
# must be decimated; the skin weights are worked out on a welded copy (WELD) and copied back onto it (see weights).
tris = sum(len(p.vertices) - 2 for p in body.data.polygons)
WELD = None
if TRIS < tris:
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bm.to_mesh(body.data)
    bm.free()
    dec = body.modifiers.new("dec", "DECIMATE")
    dec.ratio = TRIS / sum(len(p.vertices) - 2 for p in body.data.polygons)
    bpy.ops.object.modifier_apply(modifier="dec")
else:
    WELD = body.copy()
    WELD.data = body.data.copy()
    bpy.context.scene.collection.objects.link(WELD)
    bm = bmesh.new()
    bm.from_mesh(WELD.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bm.to_mesh(WELD.data)
    bm.free()
body.data.transform(Matrix.Scale(S, 4))
if WELD is not None:
    WELD.data.transform(Matrix.Scale(S, 4))
print("tris", tris, "->", sum(len(p.vertices) - 2 for p in body.data.polygons))

# --- the pack's skeleton, bent onto her
bpy.ops.import_scene.gltf(filepath=UBC)
arm = [o for o in bpy.context.scene.objects if o.type == "ARMATURE"][0]
for o in list(bpy.context.scene.objects):
    if o.type == "MESH" and o != body and o != WELD:
        bpy.data.objects.remove(o, do_unlink=True)
assert arm.matrix_world == Matrix.Identity(4), arm.matrix_world
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode="EDIT")
eb = arm.data.edit_bones
old = {b.name: (b.matrix.copy(), b.head.copy(), b.tail.copy(), b.length) for b in eb}
new = {}  # name -> (rotation delta, new head, length ratio)


def place(b):
    M, h, t, ln = old[b.name]
    p = b.parent
    if p is not None:
        pr, ph, pk = new[p.name]
        hp = ph + pr @ ((h - old[p.name][1]) * pk)
        rp = pr
    else:
        hp, rp, pk = h * S, Matrix.Identity(3), S
    if b.name in JOINTS:
        H, T = (Vector(v) * S for v in JOINTS[b.name])
        if b.name in KEEP_DIR:
            r = rp
        else:
            d0 = rp @ (t - h).normalized()
            r = d0.rotation_difference((T - H).normalized()).to_matrix() @ rp
        hp, k = H, (T - H).length / ln
    else:
        r, k = rp, pk
    new[b.name] = (r, hp, k)
    b.matrix = Matrix.Translation(hp) @ (r @ M.to_3x3()).to_4x4()
    b.length = ln * k
    for c in b.children:
        place(c)


for b in [b for b in eb if b.parent is None]:
    place(b)
bpy.ops.object.mode_set(mode="OBJECT")

# --- weights
bpy.ops.object.select_all(action="DESELECT")
(WELD or body).select_set(True)
arm.select_set(True)
bpy.context.view_layer.objects.active = arm
KEEP_W = "--keep-weights" in sys.argv  # (a VRoid character: its own skin weights, already named for these bones)
if KEEP_W:
    if WELD is not None:
        bpy.data.objects.remove(WELD, do_unlink=True)
        WELD = None
    body.parent = arm  # (ARMATURE_NAME parenting left her in a T-pose in Godot: a plain modifier, as before)
    md = body.modifiers.new("Armature", "ARMATURE")
    md.object = arm
else:
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
if WELD is not None:  # (the welded copy's weights onto the untouched mesh, vertex by nearest vertex)
    for g in WELD.vertex_groups:
        body.vertex_groups.new(name=g.name)
    dt = body.modifiers.new("weights", "DATA_TRANSFER")
    dt.object = WELD
    dt.use_vert_data = True
    dt.data_types_verts = {"VGROUP_WEIGHTS"}
    dt.vert_mapping = "NEAREST"
    dt.layers_vgroup_select_src = "ALL"
    dt.layers_vgroup_select_dst = "NAME"
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.modifier_apply(modifier="weights")
    bpy.data.objects.remove(WELD, do_unlink=True)
    body.parent = arm
    md = body.modifiers.new("Armature", "ARMATURE")
    md.object = arm
vg = body.vertex_groups
if not KEEP_W:
    head_vs = [v.index for v in body.data.vertices if v.co.z > NECK_Z * S + 0.01]
    for g in vg:
        g.remove(head_vs)
    vg["Head"].add(head_vs, 1.0, "REPLACE")
    # the jaw's underside hangs below that line, in front of the neck, and was left on neck_01 / spine_03: the chin
    # stretched when she jogged (2026-11-02, the Developer). The chin's bottom is the biggest step forward in the centre
    # line's front going up, within 4 cm under the neck line (the neck, then the jaw: searched wider, a thin slice of
    # the back alone and the mouth both faked one); from there up each vertex in front of the neck goes to Head by how far
    # in front it is (wholly 1.2 cm out), so the collar below the chin stays on the body
    vs = body.data.vertices
    mid = [v for v in vs if abs(v.co.x) < 0.02 * S and (NECK_Z - 0.08) * S < v.co.z < (NECK_Z + 0.02) * S]
    prof = []  # (z, front y) every 5 mm going up
    z = (NECK_Z - 0.08) * S
    while z < (NECK_Z + 0.02) * S:
        sl = [v.co.y for v in mid if z <= v.co.z < z + 0.005 * S]
        if sl and min(sl) < 0.0:  # (a slice with no front vertex in the strip sees only her back)
            prof.append((z, min(sl)))
        z += 0.005 * S
    jumps = [(y0 - y1, z1, y0) for (z0, y0), (z1, y1) in zip(prof, prof[1:])
             if (NECK_Z - 0.04) * S <= z1 <= (NECK_Z + 0.01) * S]
    j = max(jumps, default=None)
    chin = (j[1], j[2]) if j and j[0] > 0.02 * S else None
    if chin:
        chin_z, neck_y = chin
        hw = vg["Head"]
        n = 0
        for v in vs:
            if v.co.z >= chin_z - 0.006 * S and v.co.z <= NECK_Z * S + 0.01 and v.co.y < neck_y:
                w = min(1.0, (neck_y - v.co.y) / (0.012 * S))
                for e in v.groups:
                    e.weight *= 1.0 - w
                hw.add([v.index], w, "ADD")
                n += 1
        print("CHIN at %.3f (her frame), neck front %.3f: %d jaw vertices onto Head" % (chin_z / S, neck_y / S, n))
    else:
        print("CHIN not found: jaw weights left as they are")
for side in ("l", "r"):
    hand = vg.get("hand_" + side) or vg.new(name="hand_" + side)
    for g in [g for g in vg if g.name.endswith("_" + side) and g.name.split("_")[0] in ("index", "middle", "pinky", "ring", "thumb")]:
        for v in body.data.vertices:
            for e in v.groups:
                if e.group == g.index and e.weight > 0:
                    hand.add([v.index], e.weight, "ADD")
        vg.remove(g)
# arms and legs kept apart (the Developer, 2026-11-02: "the legs seem attached to the hands around the thigh"): the hands
# hang against the thighs at rest, so the automatic weights let thigh skin follow the hand and hand skin the thigh. A
# point with both keeps only the limb whose bones it sits nearer (closest point on the bone segments), then renormalises.
if not KEEP_W:
    from mathutils.geometry import intersect_point_line

    def seg_d(p, b):
        q, t = intersect_point_line(p, b.head_local, b.tail_local)
        q = b.head_local if t < 0 else b.tail_local if t > 1 else q
        return (p - q).length

    ARM_P, LEG_P = ("upperarm", "lowerarm", "hand"), ("thigh", "calf", "foot", "ball")
    arm_g = {g.index for g in vg if g.name.startswith(ARM_P)}
    leg_g = {g.index for g in vg if g.name.startswith(LEG_P)}
    arm_b = [b for b in arm.data.bones if b.name.startswith(ARM_P) and b.use_deform]
    leg_b = [b for b in arm.data.bones if b.name.startswith(LEG_P) and b.use_deform]
    # (a point with ONLY hand weights on the jeans stretched up to the jogging hand, 2026-11-02: any point on one limb's
    # weights that sits clearly nearer the other limb's bones (MARGIN) moves to it; a point left with no weights goes
    # wholly to its nearest bone of the limb it is on)
    MARGIN = 0.75
    by_name = {g.name: g.index for g in vg}
    mw = body.matrix_world
    fixed = 0
    for v in body.data.vertices:
        gs = {e.group: e.weight for e in v.groups if e.weight > 0}
        on_arm, on_leg = arm_g & gs.keys(), leg_g & gs.keys()
        if not (on_arm or on_leg):
            continue
        p = mw @ v.co
        da = {b.name: seg_d(p, b) for b in arm_b}
        dl = {b.name: seg_d(p, b) for b in leg_b}
        a_min, l_min = min(da.values()), min(dl.values())
        if on_arm and on_leg:
            keep, drop, near = (arm_g, leg_g, da) if a_min < l_min else (leg_g, arm_g, dl)
        elif on_arm and l_min < MARGIN * a_min:
            keep, drop, near = leg_g, arm_g, dl
        elif on_leg and a_min < MARGIN * l_min:
            keep, drop, near = arm_g, leg_g, da
        else:
            continue
        for gi in drop & gs.keys():
            vg[gi].remove([v.index])
            del gs[gi]
        if not gs:
            bn = min(near, key=near.get)
            gi = by_name.get(bn)
            if gi is None:
                gi = vg.new(name=bn).index
                by_name[bn] = gi
            gs = {gi: 1.0}
        tot = sum(gs.values())
        for gi, w in gs.items():
            vg[gi].add([v.index], w / tot, "REPLACE")
        fixed += 1
    print("arm/leg weights separated on", fixed, "vertices")
    # where the sheet's hand touched the thigh Meshy fused them: faces joining a hand point to a thigh point stretched
    # into a web when she jogged (the master, 2026-11-02). Those faces go (a small gap on the palm and thigh, hidden).
    limb = []
    for v in body.data.vertices:
        a = sum(e.weight for e in v.groups if e.group in arm_g)
        l = sum(e.weight for e in v.groups if e.group in leg_g)
        limb.append(1 if a > 0.5 else 2 if l > 0.5 else 0)
    web = [p.index for p in body.data.polygons if {limb[i] for i in p.vertices} >= {1, 2}]
    if web:
        import bmesh as _bm
        b = _bm.new()
        b.from_mesh(body.data)
        b.faces.ensure_lookup_table()
        cut_v = {v.index for i in web for v in b.faces[i].verts}
        _bm.ops.delete(b, geom=[b.faces[i] for i in web], context="FACES_ONLY")
        # each opening the cut leaves (the inside showed as dark spots on the thighs) is capped, the cap taking the
        # mean UV of its rim (the jeans or skin round it): a hole is a loop of rim edges, one limb's points only
        b.verts.ensure_lookup_table()
        # (one opening's rim runs round the hand AND the thigh: capping it whole would rebuild the web, so each limb's
        # part of the rim gets its own fan to a new point at its middle, which takes the nearest rim point's weights)
        def e_limb(e):
            s = {limb[v.index] for v in e.verts} - {0}
            return next(iter(s)) if len(s) == 1 else 0

        rim = [e for e in b.edges if e.is_boundary and all(v.index in cut_v for v in e.verts) and e_limb(e)]
        uvl = b.loops.layers.uv.active
        dl = b.verts.layers.deform.active
        capped, seen = 0, set()
        for e0 in rim:
            if e0 in seen:
                continue
            side, chain, stack = e_limb(e0), [], [e0]
            seen.add(e0)
            while stack:
                e = stack.pop()
                chain.append(e)
                for v in e.verts:
                    for e2 in v.link_edges:
                        if e2 not in seen and e2 in rim and e_limb(e2) == side:
                            seen.add(e2)
                            stack.append(e2)
            vs = list({v for e in chain for v in e.verts})
            if len(chain) < 2:
                continue
            ctr = sum((v.co for v in vs), vs[0].co * 0) / len(vs)
            uv = [l[uvl].uv.copy() for v in vs for l in v.link_loops]
            mu = sum(uv, uv[0] * 0) / len(uv)
            c = b.verts.new(ctr)
            src = min(vs, key=lambda v: (v.co - ctr).length)
            c[dl].clear()
            for gi, w in src[dl].items():
                c[dl][gi] = w
            new = []
            for e in chain:
                v1, v2 = e.verts
                f0 = e.link_faces[0]  # (the cap's winding follows the face already on the rim edge)
                if any(l.vert is v1 and l.link_loop_next.vert is v2 for l in f0.loops):
                    v1, v2 = v2, v1
                try:
                    f = b.faces.new((v1, v2, c))
                except ValueError:
                    continue
                for l in f.loops:
                    l[uvl].uv = mu
                new.append(f)
            capped += 1
        b.to_mesh(body.data)
        b.free()
        print("openings capped:", capped)
    print("hand-to-thigh web faces cut:", len(web))
empty = [b.name for b in arm.data.bones if b.use_deform and b.name not in vg]
print("bones with no weights", len(empty))
if len(args) > 2:
    bpy.ops.wm.save_as_mainfile(filepath=args[2])
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_animations=False)
print("saved", out)
