"""The A-6 Intruder TSA (Japan: Type-81 Wadatsumi) (the Developer 2026-11-03: "amphibious mech ... full triangle model. Cut down to sensible triangle
and rig up a suitable skeleton for it. It only needs simple walking animations since its a fat lumbering bastard";
25 m tall). Source: art-inbox/mech/AmphibiousMech_FullTriangles.fbx (1.04 M triangles, one mesh, untextured; its
reference art-inbox/AMPHIBIOUSTHINGY.jpg and GPT's spec in art-inbox/mech/1.html).

  - scaled to 25 m (the soles at 0), centred, facing -y (Blender) = -z (Godot);
  - cut down (a collapse decimate) to TRIS;
  - a mech skeleton (Blender armature): root > pelvis > spine > chest > head, chest > upper arm > forearm (the
    gauntlet, its fist and guns), pelvis > thigh > shin > foot; the pods, the shoulder fins and the dorsal spike ride
    the chest (they're the backpack's), the pelvis spike the pelvis;
  - rigid skinning: every vertex wholly on one bone (armour plates move as plates, no rubber), picked by where it lies
    (region rules over the joints, J, measured off the 25 m orthographic views);
  - actions: "walk" (a slow heavy cycle, in place: WALK_T s a cycle, short strides, the hips dropping and rolling onto
    each planted leg, the chest swaying and counter-twisting, the gauntlets swinging a little) and "idle".

Run: blender -b --python tools/blender/a6_wadatsumi.py [-- --shots=<dir>]
Out: assets/units/a6/a6_wadatsumi.glb (the mesh, the skin, the two actions), assets/units/a6/src/a6_wadatsumi.blend
"""
import bmesh
import bpy
import math
import os
import sys
from mathutils import Vector, Matrix

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, "art-inbox", "mech", "AmphibiousMech_FullTriangles.fbx")
# A6_FAR=1: the far LOD (the Developer 2026-11-04: "build some far off models as well"): the same build at
# A6_TRIS 3000 with its own detail map (its own UVs), a6_wadatsumi_far.glb / a6_detail_far.png
FAR = os.environ.get("A6_FAR", "0") == "1"
SUFFIX = "_far" if FAR else ""
OUT = os.path.join(ROOT, "assets", "units", "a6", "a6_wadatsumi%s.glb" % SUFFIX)
HEIGHT = 25.0
TRIS = int(os.environ.get("A6_TRIS", "3000" if FAR else "20000"))
FPS = 30
WALK_T = 2.6  # s a full cycle (two steps)

# The joints (Blender: x right, y back (+y = rear), z up; the right side +x, mirrored), measured off the views.
J = {"pelvis": Vector((0, 0.0, 11.0)), "spine": Vector((0, 0.2, 12.3)), "chest": Vector((0, 0.2, 14.0)),
     "neck": Vector((0, -0.6, 15.6)), "head_top": Vector((0, -1.4, 17.5)),
     "shoulder": Vector((4.6, 0.3, 16.3)), "elbow": Vector((7.6, 1.4, 13.8)), "hand": Vector((8.4, -3.8, 13.0)),
     "hip": Vector((2.9, -0.3, 10.6)), "knee": Vector((4.0, 0.3, 5.8)), "ankle": Vector((4.4, 0.2, 1.7)),
     "toe": Vector((4.6, -3.0, 0.3))}
# The pods' pylons (the Developer 2026-11-07: "they have their own little pylons the big cannons are sat on so they can be the part
# that moves"): each pod and its pylon one piece on a bone of its own ("pod.R" / "pod.L", off the chest), pivoting at the pylon's
# foot on the top of the shoulder fin, where it's cut (and capped) from the body; scripts/a6_aim.gd lays them a little on their target.
POD_PIV = Vector((2.9, -0.6, 18.4))

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.fbx(filepath=SRC)
me_ob = [o for o in bpy.context.scene.objects if o.type == "MESH"][0]
for o in list(bpy.context.scene.objects):
    if o is not me_ob:
        bpy.data.objects.remove(o)
bpy.context.view_layer.objects.active = me_ob
me_ob.select_set(True)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
me_ob.name = me_ob.data.name = "wadatsumi"
vs = [v.co for v in me_ob.data.vertices]
lo = Vector([min(v[k] for v in vs) for k in range(3)])
hi = Vector([max(v[k] for v in vs) for k in range(3)])
k = HEIGHT / (hi.z - lo.z)
for v in me_ob.data.vertices:
    v.co = Vector(((v.co.x - (lo.x + hi.x) / 2) * k, (v.co.y - (lo.y + hi.y) / 2) * k, (v.co.z - lo.z) * k))

# --- cut down ---------------------------------------------------------------------------------------------------
n0 = len(me_ob.data.polygons)
md = me_ob.modifiers.new("dec", "DECIMATE")
md.ratio = TRIS / max(n0, 1)
md.use_symmetry = True
md.symmetry_axis = "X"
bpy.ops.object.modifier_apply(modifier=md.name)
for p in me_ob.data.polygons:
    p.use_smooth = False
print("A6 DECIMATE: %d -> %d triangles" % (n0, len(me_ob.data.polygons)))

# --- the shoulder pods' autocannons (the Developer 2026-11-03: "those pintle shoulder things are autocannons ...
# just add a barrel coming out of the model (it seems to have a sealed cover in the model since its an amphibious
# mech)"): a barrel out of each pod's round front cover, forward: a collar on the cover, the barrel, a muzzle brake
# with a dark bore. POD_GUN: the cover's middle (Blender frame, +x the right; mirrored), measured off the views.
# (the Developer 2026-11-04: "sink the autocannon barrel right back into the body of the housing so its just
# protruding", "remove the yellow bit in the barrel": the barrel runs back BARREL_IN into the pod and shows
# BARREL_L past the cover; the bore is dark, not lit)
POD_GUN = Vector((4.35, -5.7, 21.25))
BARREL_L, BARREL_R, BARREL_IN = 1.6, 0.32, 3.0
BARRELS = []  # (the faces added: their colour classes, after)


def _prism(bm, a, b, r, n=10):
    d = (b - a).normalized()
    u = d.orthogonal().normalized()
    w = d.cross(u)
    ra = [bm.verts.new(a + (u * math.cos(t) + w * math.sin(t)) * r) for t in (2 * math.pi * k / n for k in range(n))]
    rb = [bm.verts.new(b + (u * math.cos(t) + w * math.sin(t)) * r) for t in (2 * math.pi * k / n for k in range(n))]
    fs = [bm.faces.new((ra[k], ra[(k + 1) % n], rb[(k + 1) % n], rb[k])) for k in range(n)]
    fs.append(bm.faces.new(list(reversed(ra))))
    fs.append(bm.faces.new(rb))
    return fs


# The wrist guns (the Developer 2026-11-04: "remove the yellow from the gun barrels and clean their ends up they have
# a bit of black texture overlap, give barrels their own texture"): the decimated stubs out of each gauntlet's face
# cut away and two clean 36 mm barrels in their place (WRIST_GUN: the upper one's axis, mirrored; WRIST_DZ down to
# the lower), run back into the gauntlet, a slim muzzle sleeve, a dark bore. Every barrel's faces are class "barrel"
# (their own material: scripts/a6_livery.gd, shaders/a6_barrel.gdshader), unwrapped round their axis and carrying
# their heat line in UV2 (x: 0 the breech .. 1 the muzzle; y: 0 the pods, 1 the wrists; see the UVs below).
WRIST_GUN = Vector((8.3, -5.5, 13.25))
WRIST_DZ = -0.65
WRIST_L, WRIST_R = 1.45, 0.15
GUN_AXES = []  # (start, direction, length, gun: 0 pods / 1 wrists) per barrel


def _stub(c):  # (the old wrist barrel stubs: proud of the gauntlet's face, round the two barrels' line)
    return 8.0 < abs(c.x) < 8.6 and c.y < -6.1 and 12.3 < c.z < 13.5


bm = bmesh.new()
bm.from_mesh(me_ob.data)
dead = [f for f in bm.faces if _stub(f.calc_center_median())]
bmesh.ops.delete(bm, geom=dead, context="FACES")
bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
print("A6 WRIST STUBS: %d faces cut" % len(dead))
fwd = Vector((0, -1, 0))
for sx in (1.0, -1.0):
    c = Vector((POD_GUN.x * sx, POD_GUN.y, POD_GUN.z))
    BARRELS += [("secondary", f) for f in _prism(bm, c + fwd * -0.4, c + fwd * 0.35, BARREL_R * 1.9, 12)]  # the collar
    BARRELS += [("barrel", f) for f in _prism(bm, c - fwd * BARREL_IN, c + fwd * BARREL_L, BARREL_R, 10)]  # the barrel
    m0 = c + fwd * (BARREL_L - 0.55)  # (2026-11-04: "shrinkel the muffles on the ends": a slim brake)
    BARRELS += [("barrel", f) for f in _prism(bm, m0, m0 + fwd * 0.6, BARREL_R * 1.2, 8)]  # the muzzle brake
    BARRELS += [("dark", f) for f in _prism(bm, m0 + fwd * 0.6, m0 + fwd * 0.62, BARREL_R * 0.7, 8)]  # the bore
    GUN_AXES.append((c - fwd * BARREL_IN, fwd, BARREL_IN + BARREL_L + 0.05, 0))
    for dz in (0.0, WRIST_DZ):
        w0 = Vector((WRIST_GUN.x * sx, WRIST_GUN.y, WRIST_GUN.z + dz))
        BARRELS += [("barrel", f) for f in _prism(bm, w0, w0 + fwd * WRIST_L, WRIST_R, 10)]
        s0 = w0 + fwd * (WRIST_L - 0.22)
        BARRELS += [("barrel", f) for f in _prism(bm, s0, s0 + fwd * 0.24, WRIST_R * 1.2, 10)]  # the muzzle sleeve
        BARRELS += [("dark", f) for f in _prism(bm, s0 + fwd * 0.24, s0 + fwd * 0.255, WRIST_R * 0.62, 8)]  # the bore
        GUN_AXES.append((w0, fwd, WRIST_L + 0.03, 1))
bmesh.ops.recalc_face_normals(bm, faces=[f for _, f in BARRELS])
bm.faces.index_update()
BARREL_IDX = {f.index: c for c, f in BARRELS}
bm.to_mesh(me_ob.data)
bm.free()

# --- the skeleton -----------------------------------------------------------------------------------------------
arm_data = bpy.data.armatures.new("wadatsumi_rig")
rig = bpy.data.objects.new("wadatsumi_rig", arm_data)
bpy.context.scene.collection.objects.link(rig)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode="EDIT")
eb = arm_data.edit_bones


def bone(name, head, tail, parent=None):
    b = eb.new(name)
    b.head, b.tail = head, tail
    if parent:
        b.parent = eb[parent]
        b.use_connect = False
    return b


def mx(v, s):
    return Vector((v.x * s, v.y, v.z))


bone("root", Vector((0, 0, 0)), Vector((0, 0, 2.0)))
bone("pelvis", J["pelvis"], J["spine"], "root")
bone("spine", J["spine"], J["chest"], "pelvis")
bone("chest", J["chest"], J["neck"], "spine")
bone("head", J["neck"], J["head_top"], "chest")
for s, sd in ((1.0, "R"), (-1.0, "L")):
    bone("upperarm." + sd, mx(J["shoulder"], s), mx(J["elbow"], s), "chest")
    bone("pod." + sd, mx(POD_PIV, s), mx(POD_PIV + Vector((0, 0, 2.0)), s), "chest")
    bone("forearm." + sd, mx(J["elbow"], s), mx(J["hand"], s), "upperarm." + sd)
    bone("thigh." + sd, mx(J["hip"], s), mx(J["knee"], s), "pelvis")
    bone("shin." + sd, mx(J["knee"], s), mx(J["ankle"], s), "thigh." + sd)
    bone("foot." + sd, mx(J["ankle"], s), mx(J["toe"], s), "shin." + sd)
bpy.ops.object.mode_set(mode="OBJECT")


# --- rigid skinning ---------------------------------------------------------------------------------------------
# (the original single-shell model: the Developer 2026-11-04 tried Meshy's split rebuild (git e7d7ecb2b..e11f9f816,
# models-inbox/a6_split) and went back: "go back to the older model this one looks a bit janky and butchered")
# (the knee: tried at the Developer's marked armour seam, 7.1 m slanting (git 0b5095345); the walk compared, they kept
# the old: "stick with the old")
def part_of(p):
    s = "R" if p.x >= 0 else "L"
    q = Vector((abs(p.x), p.y, p.z))
    if q.z < J["ankle"].z + 0.25 and q.x > 1.2:
        return "foot." + s
    if q.z < J["knee"].z - 0.2 and q.x > 1.4:
        return "shin." + s
    # the gauntlet: the forearm, its fist and guns, ONE piece (2026-11-07: by x > 6 alone its inner half rode the upper arm
    # and its lower inner edge the chest, a jagged seam the length of it)
    if (q.x > 6.0 and 9.8 < q.z < 16.2) or (q.x > 5.0 and 11.1 < q.z < 15.4) or (q.x > 4.8 and q.y < -1.5 and 11.1 < q.z < 16.2):
        return "forearm." + s
    if q.z > J["knee"].z - 0.2 and ((q.z < J["hip"].z + 0.5 and q.x > 1.5) or (q.z < J["hip"].z + 1.1 and q.x > 2.3 and q.x < 4.0)):
        return "thigh." + s  # (+ the thigh armour's top edge over the hip, outboard of the skirt)
    if q.x < 1.3 and q.z < J["pelvis"].z + 0.6:  # the pelvis and its hanging spike
        return "pelvis"
    if q.x < 1.15 and 15.8 < q.z < 18.3 and q.y < -0.8:  # the head: the visor and its eyes, sunk in the chest's V (not the V)
        return "head"
    # the upper arm: the shoulder joint under the fin down to the gauntlet (the fins ride the chest)
    if 4.0 < q.x <= 6.0 and 12.5 < q.z < 16.8 and q.y > -2.2:
        return "upperarm." + s
    if q.z < J["spine"].z + 0.4 and q.x < 2.6:
        return "spine"
    # the pod and its pylon (above the shoulder fin; the dorsal spike, inboard of 0.9 m, stays on the chest)
    if (q.x > 1.5 and q.z > 20.5) or (q.x > 2.2 and q.z > 19.4) or (1.7 < q.x < 4.2 and q.z > POD_PIV.z):
        return "pod." + s
    return "chest"


# RIGID PLATES (the Developer 2026-11-04: "check its skeleton i think its arm is rigged up somewhere on its body", "or the
# pintles, i see something stretching"): the decimated shell is one connected mesh, so a vertex-by-vertex region test
# left ~1650 faces straddling two bones (body to upper arm and gauntlet, thigh, shin, foot), stretched whenever a joint
# moved. Now each FACE goes to one bone (by its centre) and the shell is cut along the seams between bones, every
# vertex owned by one: the joints part like armour plates, nothing stretches.
bm = bmesh.new()
bm.from_mesh(me_ob.data)
bm.faces.ensure_lookup_table()
fb = [part_of(f.calc_center_median()) for f in bm.faces]
# THE SEAMS SNAPPED TO THE ARMOUR (2026-11-07): by centre alone a cut wanders across a plate (a jagged bite out of the
# gauntlet, left riding the chest) and leaves chips. Each plate (faces under 28 degrees of each other) goes whole to
# the bone most of its area votes for, if that's at least 60%; then any island of a bone under 16 faces joins the bone
# round it. (A plate running over a knee or ankle keeps its split: those seams are blended, below.)
def _small_joint(a, b_):
    pair = {a.split(".")[0], b_.split(".")[0]}
    return a[-1] == b_[-1] and pair in ({"thigh", "shin"}, {"shin", "foot"})


_plate = {}
for _f0 in bm.faces:
    if _f0.index in _plate:
        continue
    _members, _st = [], [_f0]
    _plate[_f0.index] = _f0.index
    while _st:
        _f = _st.pop()
        _members.append(_f)
        for _e in _f.edges:
            if len(_e.link_faces) == 2 and _e.calc_face_angle(0.0) < math.radians(28.0):
                for _g in _e.link_faces:
                    if _g.index not in _plate:
                        _plate[_g.index] = _f0.index
                        _st.append(_g)
    _v = {}
    for _f in _members:
        _v[fb[_f.index]] = _v.get(fb[_f.index], 0.0) + _f.calc_area()
    _win = max(_v, key=_v.get)
    if _v[_win] >= 0.6 * sum(_v.values()):
        for _f in _members:
            _was = fb[_f.index]
            if _was == _win or _small_joint(_was, _win):
                continue
            if _was.split(".")[0] in ("thigh", "shin", "foot") and _win in ("chest", "spine", "pelvis") and sum(_v.values()) > 6.0:
                continue  # (never a leg's big plate onto the body: it hung there as the leg swung away; a small
                # hip plate goes whole, or it's cut in sawteeth along its triangles)
            fb[_f.index] = _win
_done = set()
_merged = 0
for _f0 in bm.faces:
    if _f0.index in _done:
        continue
    _isl, _st, _round = [], [_f0], {}
    _done.add(_f0.index)
    while _st:
        _f = _st.pop()
        _isl.append(_f)
        for _e in _f.edges:
            for _g in _e.link_faces:
                if fb[_g.index] == fb[_f0.index]:
                    if _g.index not in _done:
                        _done.add(_g.index)
                        _st.append(_g)
                else:
                    _round[fb[_g.index]] = _round.get(fb[_g.index], 0) + 1
    if len(_isl) < 16 and _round:
        _to = max(_round, key=_round.get)
        for _f in _isl:
            fb[_f.index] = _to
        _merged += len(_isl)
print("A6 SEAMS: %d faces in stray islands merged" % _merged)
# (the knees and ankles: their seams are BLENDED, not cut (the Developer 2026-11-04, after the walk: cut there, the
# joints opened light cracks as they bent): a vertex on one is shared half and half by the two bones, so the plates
# stay closed; a leg's joints bend little enough that nothing visibly stretches)
# (and the body's own small joints: waist and neck, 2026-11-07; measured over the walk they open 0.5 m and 0.2 m cut)
def _leg_joint(a, b_):
    pair = {a.split(".")[0], b_.split(".")[0]}
    if pair in ({"chest", "spine"}, {"pelvis", "spine"}, {"chest", "head"}):
        return True
    # (the pods' pylons, 2026-11-07, the Developer: "a little patching of the tears on that pylon as it moves": cut, the pylon's foot
    # opened a dark crack as the pod laid over; it turns at most 12 degrees (A6Aim.POD_MAX), so blended it just leans, closed)
    if pair == {"chest", "pod"}:
        return True
    return a[-1] == b_[-1] and pair in ({"thigh", "shin"}, {"shin", "foot"})


seam = [e for e in bm.edges if len(e.link_faces) == 2 and fb[e.link_faces[0].index] != fb[e.link_faces[1].index]
        and not _leg_joint(fb[e.link_faces[0].index], fb[e.link_faces[1].index])]
bmesh.ops.split_edges(bm, edges=seam)
bm.verts.ensure_lookup_table()
vb = {}
for f in bm.faces:
    for v in f.verts:
        vb.setdefault(v.index, set()).add(fb[f.index])
# THE CAPS (the Developer 2026-11-07: "check and try to patch seams in the joints where it walks"): the joints that stay
# cut (hips, shoulders, gauntlets: over the walk they open up to 1.4 m, too far to blend without stretching) left the
# shell open, and through a hole there's only sky. Each open edge loop is closed with a flat dark inner face on its own
# bone (class "dark": BARREL_IDX below), so a gap shows the machine's dark insides. At rest two caps meet back to back.
_open = [e for e in bm.edges if e.is_boundary]
_caps = bmesh.ops.holes_fill(bm, edges=_open, sides=0)["faces"]
for _f in _caps:
    for _e in _f.edges:  # (wound with the shell: facing outward, seen from the other side of the gap)
        if len(_e.link_faces) == 2 and not _e.is_contiguous:
            _f.normal_flip()
            break
_caps = bmesh.ops.triangulate(bm, faces=_caps, quad_method="BEAUTY", ngon_method="BEAUTY")["faces"]
# (a loop pinched at a corner won't fill: what's left is closed by a fan from its middle, a triangle per edge)
_seen = set()
_fans = 0
bm.verts.index_update()
for _e0 in [e for e in bm.edges if e.is_boundary]:
    if _e0 in _seen:
        continue
    _run, _st = [], [_e0]
    _seen.add(_e0)
    while _st:
        _e = _st.pop()
        _run.append(_e)
        for _v in _e.verts:
            for _n in _v.link_edges:
                if _n.is_boundary and _n not in _seen:
                    _seen.add(_n)
                    _st.append(_n)
    _vs = {v for e in _run for v in e.verts}
    _tally = {}
    for _v in _vs:
        for _o in vb.get(_v.index, ()):
            _tally[_o] = _tally.get(_o, 0) + 1
    _mid = bm.verts.new(sum((v.co for v in _vs), Vector()) / len(_vs))
    bm.verts.index_update()
    vb[_mid.index] = {max(_tally, key=_tally.get)}
    for _e in _run:
        _l = _e.link_loops[0]
        bm.faces.new((_l.link_loop_next.vert, _l.vert, _mid))
        _fans += 1
_left = sum(1 for e in bm.edges if e.is_boundary)
print("A6 CAPS: %d fan triangles" % _fans)
bm.faces.index_update()
for _f in bm.faces:
    if _f.index >= len(fb):
        BARREL_IDX[_f.index] = "dark"
print("A6 CAPS: %d open edges, %d cap triangles, %d edges still open" % (len(_open), len(_caps), _left))
bm.to_mesh(me_ob.data)
bm.free()
groups = {b.name: me_ob.vertex_groups.new(name=b.name) for b in arm_data.bones}
counts = {}
blended = 0
for v in me_ob.data.vertices:
    owners = sorted(vb.get(v.index) or {part_of(v.co)})
    if len(owners) > 1:
        blended += 1
    for nm in owners:
        groups[nm].add([v.index], 1.0 / len(owners), "REPLACE")
        counts[nm] = counts.get(nm, 0) + 1
print("A6 SKIN: %d seam edges cut, %d joint vertices blended;" % (len(seam), blended), counts)
me_ob.parent = rig
mod = me_ob.modifiers.new("rig", "ARMATURE")
mod.object = rig

# --- the actions ------------------------------------------------------------------------------------------------
rig.animation_data_create()
bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode="POSE")
pb = rig.pose.bones
for b in pb:
    b.rotation_mode = "QUATERNION"
REST = {b.name: b.bone.matrix_local.to_3x3() for b in pb}  # (each bone's rest axes in the rig's frame)
_rot = {}  # bone -> its accumulated world-frame rotation this pose


def key_all(f):
    for b in pb:
        b.keyframe_insert("rotation_quaternion", frame=f)
        b.keyframe_insert("location", frame=f)


def reset():
    _rot.clear()
    for b in pb:
        b.rotation_quaternion = (1, 0, 0, 0)
        b.location = (0, 0, 0)


def turn(name, axis, deg):
    """Bone `name` turned by deg about a world axis ("x": pitch (+: the part's lower end back), "y": roll, "z": yaw),
    relative to its parent (the bones' own rolls don't matter)."""
    from mathutils import Quaternion
    ax = {"x": Vector((1, 0, 0)), "y": Vector((0, 1, 0)), "z": Vector((0, 0, 1))}[axis]
    q = Quaternion(REST[name].inverted() @ ax, math.radians(deg))
    pb[name].rotation_quaternion = q @ pb[name].rotation_quaternion


_air = [0.0]  # (a pose's height off the ground: the knock-downs' throw and bounce)


def make_action(name, frames, pose):
    act = bpy.data.actions.new(name)
    rig.animation_data.action = act
    for f in range(0, frames + 1, 2):
        reset()
        _air[0] = 0.0
        pose(f / frames)
        # (the lowest sole put on the ground: the body's height worked out from the posed mesh each key)
        bpy.context.view_layer.update()
        ev = me_ob.evaluated_get(bpy.context.evaluated_depsgraph_get())
        m = ev.to_mesh()
        low = min(v.co.z for v in m.vertices)
        ev.to_mesh_clear()
        loc = pb["root"].location
        pb["root"].location = (loc[0], loc[1] - low + _air[0], loc[2])  # (+ "air": thrown, a knock-down's)
        key_all(f + 1)
    act.use_fake_user = True
    return act


def walk(u):
    """u 0..1 over the cycle: the right leg forward at 0, the left at 0.5. Heavy strides: the planted leg takes the
    weight (the hips drop and roll over it), the swing leg lifts its knee and plants flat."""
    ph = 2 * math.pi * u
    s = math.sin(ph)
    for sd, sg in (("R", 1.0), ("L", -1.0)):
        a = sg * math.cos(ph)  # +1: this leg furthest forward
        lift = max(0.0, sg * s)  # (0 .. 1: this leg swinging through, off the ground)
        # (the Developer 2026-11-04: "bring the thigh a bit more forward and flex at the knee more": the swing's knee
        # higher and further out (was -24 a - 16 lift), the knee bending deeper through it (was 34 lift + 3), the
        # foot turned to match)
        turn("thigh." + sd, "x", -26.0 * a - 26.0 * lift)  # (- : the knee forward)
        turn("shin." + sd, "x", 52.0 * lift + 6.0)  # (+ : the foot back, the knee bent)
        turn("foot." + sd, "x", 22.0 * a * 0.6 - 20.0 * lift)  # (kept near flat to the ground)
        turn("upperarm." + sd, "x", 7.0 * a)  # (the arms against the legs, a little: the gauntlets are heavy)
    bob = abs(math.cos(ph))
    # (the body low with the legs spread, up over the planted leg mid-stance: the soles kept at the ground; the root's
    # y is the world's up)
    pb["root"].location = (0.0, 0.0, 0.0)  # (its height set from the soles: make_action)
    turn("pelvis", "y", 4.0 * math.cos(ph))  # the roll onto the planted leg
    turn("pelvis", "z", -6.0 * math.cos(ph))  # the hips turning with the stride
    turn("chest", "z", 9.0 * math.cos(ph))  # the chest against them
    turn("spine", "y", -2.5 * math.cos(ph))
    turn("head", "z", -4.0 * math.cos(ph))  # (the head keeping its aim ahead)


def idle(u):
    ph = 2 * math.pi * u
    turn("chest", "x", 1.2 * math.sin(ph))
    pb["pelvis"].location = (0.0, -0.08 * (1 - math.cos(ph)), 0.0)
    for sd in ("R", "L"):
        turn("thigh." + sd, "x", -2.0)
        turn("shin." + sd, "x", 4.0)
        turn("foot." + sd, "x", -2.0)


walk_act = make_action("walk", int(WALK_T * FPS), walk)
idle_act = make_action("idle", 4 * FPS, idle)
# --- the knock-downs (the Developer 2026-11-04: "give it actual animations and rigging on the skeleton to reflect a
# knockdown", "basically like a TSF for its own knockdown, joints move and articulate"): keyframed like the TSF's
# (scripts/mech_model.gd DOWN_SEQ): each a list of (time s, ease, pose); a pose is the body's tilt (P: over onto its
# back, deg; R: rolled onto its left side (+x); Y: turned left), "air" (m off the ground: thrown) and joint turns
# ((bone, axis): deg, turn()'s sense: x + the part's lower end back; "out": an arm out from the side). Missing joints
# are at the stance. Eases: 0 smooth, 1 gathering speed (falling), 2 slowing (a blow's snap), 3 even. The soles (or
# whatever's lowest) are put on the ground each key as for the walk, "air" over that.
#   knock_back      a Destroyer's charge head on: jackknifed over the blow, thrown, onto its back shoulders first with
#                   its legs up, a bounce, lying: one knee up, an arm across (lands 0.75 s; Allies.KNOCK_T)
#   knock_side_l/r  a glancing charge from its right / left: the legs knocked from under it, thrown twisting, onto its
#                   back the same (so it lies and gets up the same)
#   lie_back        lying on its back, struggling (a loop)
#   getup_back      knees drawn up, pushed up to sitting on its arms, rocked forward over its feet into a crouch, up
#                   (Allies.RISE_T)
#   fall_l / fall_r a leg gone (its left / right): the knee buckles under it, onto it, over onto that side (lands at
#                   2.4 s: Allies.FALL_T); it stays there
SIDE_K = {"R": 1.0, "L": -1.0}  # (the ".R" bones are on +x (Blender): their "out" is -y, the ".L" ones' +y)
EASES = [lambda k: k * k * (3 - 2 * k), lambda k: k * k, lambda k: 1 - (1 - k) * (1 - k), lambda k: k]


def P_(d, s=1.0):
    """A pose from a dict whose sided keys say 'n' (near: the side it goes over to, or the right) and 'f' (far);
    s +1: near is the right (R), -1: near is the left. Arms' "out" turned into y."""
    out = {}
    for k, v in d.items():
        if isinstance(k, str):
            out[k] = v * (s if k in ("R", "Y") else 1.0)
            continue
        b, ax = k
        if b.endswith(".n") or b.endswith(".f"):
            sd = ("R" if s > 0 else "L") if b.endswith(".n") else ("L" if s > 0 else "R")
            b = b[:-2] + "." + sd
        if ax == "out":
            out[(b, "y")] = out.get((b, "y"), 0.0) - SIDE_K[b[-1]] * v
        elif ax in ("y", "z") and b.split(".")[0] in ("upperarm", "forearm", "thigh", "shin", "foot"):
            out[(b, ax)] = out.get((b, ax), 0.0) + v * SIDE_K[b[-1]]
        else:
            out[(b, ax)] = out.get((b, ax), 0.0) + v * (s if ax in ("y", "z") and b in ("chest", "spine", "pelvis", "head") else 1.0)
    return out


def apply_pose(p):
    turn("root", "x", -p.get("P", 0.0))  # (over onto its back: its top toward +y)
    turn("root", "y", p.get("R", 0.0))  # (R +: rolled over toward its ".R" side, +x)
    turn("root", "z", p.get("Y", 0.0))
    _air[0] = p.get("air", 0.0)
    for k, v in p.items():
        if isinstance(k, tuple):
            turn(k[0], k[1], v)


def seq_pose(keys, t):
    """keys: [(time, ease, pose)], the first at 0. The pose at time t (each channel eased between the keys)."""
    if t <= keys[0][0]:
        return keys[0][2]
    for i in range(1, len(keys)):
        t1, e, p1 = keys[i]
        t0, _e, p0 = keys[i - 1]
        if t <= t1:
            k = EASES[e]((t - t0) / max(t1 - t0, 1e-6))
            out = {}
            for kk in set(p0) | set(p1):
                out[kk] = p0.get(kk, 0.0) + (p1.get(kk, 0.0) - p0.get(kk, 0.0)) * k
            return out
    return keys[-1][2]


def make_seq(name, keys, loop=None):
    T = keys[-1][0]
    frames = int(round(T * FPS))

    def pose(u):
        p = seq_pose(keys, u * T) if loop is None else loop(u)
        apply_pose(p)
    return make_action(name, frames, pose)


# Lying on its back (the knock-downs end here; the get-up starts here): a knee up, an arm across, the head turned.
LIE = P_({"P": 86.0, ("chest", "x"): -6.0, ("head", "x"): -14.0, ("head", "z"): 22.0,
          ("upperarm.f", "x"): -18.0, ("upperarm.f", "out"): 50.0, ("forearm.f", "x"): -30.0,
          ("upperarm.n", "x"): -50.0, ("upperarm.n", "out"): -12.0, ("forearm.n", "x"): -75.0,
          ("thigh.f", "x"): -10.0, ("shin.f", "x"): 14.0, ("foot.f", "x"): 10.0,
          ("thigh.n", "x"): -62.0, ("shin.n", "x"): 88.0, ("foot.n", "x"): 26.0})
STANCE = {}

KNOCK_BACK = [
    (0.0, 0, STANCE),
    (0.12, 2, P_({"P": 12.0, ("chest", "x"): 30.0, ("spine", "x"): 10.0, ("head", "x"): 22.0,  # punched: jackknifed over the blow
                  ("upperarm.n", "x"): -55.0, ("upperarm.f", "x"): -45.0, ("upperarm.n", "out"): 15.0, ("upperarm.f", "out"): 20.0,
                  ("forearm.n", "x"): -35.0, ("forearm.f", "x"): -25.0,
                  ("thigh.n", "x"): -28.0, ("thigh.f", "x"): -22.0, ("shin.n", "x"): 22.0, ("shin.f", "x"): 18.0})),
    (0.45, 3, P_({"P": 55.0, "air": 3.5, ("chest", "x"): 18.0, ("head", "x"): 5.0,  # thrown through the air
                  ("upperarm.n", "x"): -85.0, ("upperarm.f", "x"): -70.0, ("upperarm.n", "out"): 25.0, ("upperarm.f", "out"): 35.0,
                  ("forearm.n", "x"): -45.0, ("forearm.f", "x"): -30.0,
                  ("thigh.n", "x"): -65.0, ("thigh.f", "x"): -50.0, ("shin.n", "x"): 55.0, ("shin.f", "x"): 40.0, ("foot.n", "x"): 12.0})),
    (0.75, 1, P_({"P": 100.0, ("chest", "x"): -12.0, ("head", "x"): -20.0,  # onto its back, shoulders first, the legs up
                  ("upperarm.n", "x"): 25.0, ("upperarm.f", "x"): 30.0, ("upperarm.n", "out"): 40.0, ("upperarm.f", "out"): 45.0,
                  ("forearm.n", "x"): -20.0, ("forearm.f", "x"): -15.0,
                  ("thigh.n", "x"): -72.0, ("thigh.f", "x"): -60.0, ("shin.n", "x"): 40.0, ("shin.f", "x"): 30.0})),
    (0.95, 2, P_({"P": 80.0, "air": 1.4, ("chest", "x"): -4.0, ("head", "x"): 8.0,  # the bounce
                  ("upperarm.n", "x"): -10.0, ("upperarm.f", "x"): 0.0, ("upperarm.n", "out"): 55.0, ("upperarm.f", "out"): 60.0,
                  ("forearm.n", "x"): -35.0, ("forearm.f", "x"): -25.0,
                  ("thigh.n", "x"): -45.0, ("thigh.f", "x"): -35.0, ("shin.n", "x"): 65.0, ("shin.f", "x"): 50.0})),
    (1.2, 1, P_({"P": 89.0, ("chest", "x"): -8.0, ("head", "x"): -18.0,
                 ("upperarm.n", "x"): -30.0, ("upperarm.f", "x"): -10.0, ("upperarm.n", "out"): 20.0, ("upperarm.f", "out"): 55.0,
                 ("forearm.n", "x"): -55.0, ("forearm.f", "x"): -30.0,
                 ("thigh.n", "x"): -55.0, ("thigh.f", "x"): -20.0, ("shin.n", "x"): 75.0, ("shin.f", "x"): 25.0})),
    (1.9, 0, LIE)]


def knock_side(s):
    """s +1: hit from its left, thrown to its right (near: R); -1 the mirror."""
    return [
        (0.0, 0, STANCE),
        (0.12, 2, P_({"R": 18.0, ("chest", "z"): -20.0, ("head", "x"): 10.0, ("head", "z"): -15.0,  # the legs knocked from under it
                      ("thigh.n", "x"): -10.0, ("thigh.n", "out"): 0.0, ("thigh.f", "x"): 35.0, ("shin.f", "x"): 30.0,
                      ("upperarm.f", "x"): -60.0, ("upperarm.f", "out"): 50.0, ("upperarm.n", "out"): 35.0, ("forearm.f", "x"): -40.0}, s)),
        (0.45, 3, P_({"R": 62.0, "P": 28.0, "Y": 40.0, "air": 2.6, ("chest", "z"): -25.0, ("head", "x"): -10.0,  # thrown, twisting
                      ("upperarm.n", "x"): -40.0, ("upperarm.n", "out"): 70.0, ("upperarm.f", "x"): -85.0, ("upperarm.f", "out"): 30.0,
                      ("forearm.n", "x"): -20.0, ("forearm.f", "x"): -55.0,
                      ("thigh.n", "x"): -55.0, ("thigh.f", "x"): -20.0, ("shin.n", "x"): 60.0, ("shin.f", "x"): 35.0}, s)),
        (0.75, 1, P_({"R": 22.0, "P": 96.0, "Y": 15.0, ("chest", "x"): -10.0, ("head", "x"): -20.0,  # down onto its back and side
                      ("upperarm.n", "x"): 20.0, ("upperarm.n", "out"): 60.0, ("upperarm.f", "x"): -20.0, ("upperarm.f", "out"): 45.0,
                      ("forearm.n", "x"): -15.0, ("forearm.f", "x"): -40.0,
                      ("thigh.n", "x"): -60.0, ("thigh.f", "x"): -45.0, ("shin.n", "x"): 40.0, ("shin.f", "x"): 50.0}, s)),
        (0.95, 2, P_({"R": 8.0, "P": 80.0, "Y": 6.0, "air": 1.1,  # the bounce
                      ("upperarm.n", "out"): 55.0, ("upperarm.f", "out"): 55.0, ("upperarm.n", "x"): -10.0, ("upperarm.f", "x"): -10.0,
                      ("forearm.n", "x"): -35.0, ("forearm.f", "x"): -35.0,
                      ("thigh.n", "x"): -45.0, ("thigh.f", "x"): -35.0, ("shin.n", "x"): 65.0, ("shin.f", "x"): 55.0}, s)),
        (1.2, 1, P_({"P": 89.0, ("chest", "x"): -8.0, ("head", "x"): -18.0,
                     ("upperarm.n", "x"): -30.0, ("upperarm.f", "x"): -10.0, ("upperarm.n", "out"): 20.0, ("upperarm.f", "out"): 55.0,
                     ("forearm.n", "x"): -55.0, ("forearm.f", "x"): -30.0,
                     ("thigh.n", "x"): -55.0, ("thigh.f", "x"): -20.0, ("shin.n", "x"): 75.0, ("shin.f", "x"): 25.0})),
        (1.9, 0, LIE)]


def lie_loop(u):
    """Lying there, struggling: the arms pushing at the ground, the up knee working, the chest heaving."""
    ph = 2 * math.pi * u
    p = dict(LIE)
    def add(k, v):
        p[k] = p.get(k, 0.0) + v
    add(("chest", "x"), 5.0 * math.sin(ph))
    add(("head", "x"), 6.0 * math.sin(ph + 1.0))
    add(("head", "z"), -10.0 * math.sin(ph * 0.5) ** 2)
    add(("upperarm.L", "x"), 14.0 * math.sin(ph))
    add(("forearm.L", "x"), 10.0 * math.sin(ph + 0.6))
    add(("upperarm.R", "x"), -10.0 * math.sin(ph + 2.0))
    add(("thigh.R", "x"), 10.0 * math.sin(ph + 1.5))
    add(("shin.R", "x"), -12.0 * math.sin(ph + 1.5))
    add(("thigh.L", "x"), -6.0 * math.sin(ph + 3.0))
    return p


RISE_T = 3.4
GETUP_BACK = [  # (a heavy thing up off its back: knees drawn up, feet planted, pushed up on its arms behind it, rocked
    # forward over its feet into a crouch, up. The soles kept flat: the foot turned by its tilt less the thigh and shin)
    (0.0, 0, LIE),
    (0.8, 0, P_({"P": 80.0, ("chest", "x"): 10.0, ("head", "x"): 12.0,  # knees drawn up, the arms reaching back to the ground
                 ("thigh.n", "x"): -95.0, ("shin.n", "x"): 120.0, ("foot.n", "x"): 55.0,
                 ("thigh.f", "x"): -90.0, ("shin.f", "x"): 115.0, ("foot.f", "x"): 55.0,
                 ("upperarm.n", "x"): 55.0, ("upperarm.n", "out"): 28.0, ("forearm.n", "x"): -25.0,
                 ("upperarm.f", "x"): 50.0, ("upperarm.f", "out"): 30.0, ("forearm.f", "x"): -20.0})),
    (1.6, 0, P_({"P": 45.0, ("chest", "x"): 22.0, ("head", "x"): 12.0,  # pushed up to sitting on its arms
                 ("thigh.n", "x"): -100.0, ("shin.n", "x"): 130.0, ("foot.n", "x"): 15.0,
                 ("thigh.f", "x"): -100.0, ("shin.f", "x"): 128.0, ("foot.f", "x"): 17.0,
                 ("upperarm.n", "x"): 40.0, ("upperarm.n", "out"): 20.0, ("forearm.n", "x"): -5.0,
                 ("upperarm.f", "x"): 42.0, ("upperarm.f", "out"): 22.0, ("forearm.f", "x"): -5.0})),
    (2.3, 0, P_({"P": -15.0, ("chest", "x"): 15.0, ("head", "x"): -5.0,  # rocked forward over its feet: a crouch, the arms out ahead
                 ("thigh.n", "x"): -105.0, ("shin.n", "x"): 125.0, ("foot.n", "x"): -35.0,
                 ("thigh.f", "x"): -100.0, ("shin.f", "x"): 120.0, ("foot.f", "x"): -35.0,
                 ("upperarm.n", "x"): -50.0, ("upperarm.n", "out"): 10.0, ("forearm.n", "x"): -30.0,
                 ("upperarm.f", "x"): -45.0, ("upperarm.f", "out"): 10.0, ("forearm.f", "x"): -30.0})),
    (2.9, 0, P_({"P": -8.0, ("chest", "x"): 6.0,  # rising
                 ("thigh.n", "x"): -55.0, ("shin.n", "x"): 75.0, ("foot.n", "x"): -28.0,
                 ("thigh.f", "x"): -55.0, ("shin.f", "x"): 75.0, ("foot.f", "x"): -28.0,
                 ("upperarm.n", "x"): -20.0, ("upperarm.f", "x"): -20.0, ("forearm.n", "x"): -20.0, ("forearm.f", "x"): -20.0})),
    (RISE_T, 0, STANCE)]


def fall_leg(s):
    """s +1: its right leg gone (over to its right); -1 its left."""
    return [
        (0.0, 0, STANCE),
        (0.5, 2, P_({"R": 6.0, "P": -4.0, ("chest", "z"): 10.0, ("head", "z"): 12.0,  # the knee buckles, onto it
                     ("thigh.n", "x"): -45.0, ("shin.n", "x"): 95.0, ("foot.n", "x"): 25.0,
                     ("thigh.f", "x"): -10.0, ("shin.f", "x"): 20.0, ("thigh.f", "out"): -6.0, ("thigh.n", "out"): 8.0,
                     ("upperarm.f", "out"): 45.0, ("upperarm.f", "x"): -30.0, ("upperarm.n", "out"): 25.0, ("upperarm.n", "x"): -20.0,
                     ("forearm.n", "x"): -20.0, ("forearm.f", "x"): -30.0}, s)),
        (1.5, 0, P_({"R": 38.0, "P": -6.0, ("chest", "z"): 15.0, ("head", "z"): 20.0,  # tipping, an arm reaching for the ground
                     ("thigh.n", "x"): -50.0, ("shin.n", "x"): 100.0, ("foot.n", "x"): 20.0,
                     ("thigh.f", "x"): -25.0, ("shin.f", "x"): 30.0, ("thigh.f", "out"): -32.0, ("thigh.n", "out"): 14.0,  # (the good foot kept down)
                     ("upperarm.n", "out"): 70.0, ("upperarm.n", "x"): -35.0, ("forearm.n", "x"): -5.0,
                     ("upperarm.f", "out"): 30.0, ("upperarm.f", "x"): -60.0, ("forearm.f", "x"): -45.0}, s)),
        (2.4, 1, P_({"R": 92.0, "P": 5.0, ("chest", "z"): 6.0, ("head", "z"): 8.0,  # down on its side
                     ("thigh.n", "x"): -40.0, ("shin.n", "x"): 80.0,
                     ("thigh.f", "x"): -30.0, ("shin.f", "x"): 40.0, ("thigh.f", "out"): -18.0,
                     ("upperarm.n", "out"): 85.0, ("upperarm.n", "x"): -20.0, ("forearm.n", "x"): -10.0,
                     ("upperarm.f", "out"): 20.0, ("upperarm.f", "x"): -70.0, ("forearm.f", "x"): -40.0}, s)),
        (2.6, 2, P_({"R": 82.0, "P": 5.0, "air": 0.6,  # the bounce
                     ("thigh.n", "x"): -40.0, ("shin.n", "x"): 80.0, ("thigh.f", "x"): -35.0, ("shin.f", "x"): 50.0,
                     ("upperarm.n", "out"): 80.0, ("upperarm.f", "out"): 35.0, ("upperarm.f", "x"): -60.0, ("forearm.f", "x"): -50.0}, s)),
        (3.2, 0, P_({"R": 88.0, "P": 8.0, ("head", "z"): -10.0, ("head", "x"): 10.0,  # lying on its side: the top leg drawn up, the top arm fallen across
                     ("thigh.n", "x"): -30.0, ("shin.n", "x"): 70.0,
                     ("thigh.f", "x"): -55.0, ("shin.f", "x"): 65.0, ("foot.f", "x"): 15.0,
                     ("upperarm.n", "out"): 75.0, ("upperarm.n", "x"): -40.0, ("forearm.n", "x"): -35.0,
                     ("upperarm.f", "out"): -10.0, ("upperarm.f", "x"): -75.0, ("forearm.f", "x"): -30.0}, s))]


DOWN_ACTS = [make_seq("knock_back", KNOCK_BACK),
             make_seq("knock_side_r", knock_side(1.0)), make_seq("knock_side_l", knock_side(-1.0)),
             make_seq("lie_back", [(0.0, 0, LIE), (3.0, 0, LIE)], loop=lie_loop),
             make_seq("getup_back", GETUP_BACK),
             make_seq("fall_r", fall_leg(1.0)), make_seq("fall_l", fall_leg(-1.0))]
for act in [walk_act, idle_act] + DOWN_ACTS:  # (each action on its own NLA track: the glTF exporter writes them all)
    tr = rig.animation_data.nla_tracks.new()
    tr.name = act.name
    tr.strips.new(act.name, 1, act)
rig.animation_data.action = None
reset()
bpy.ops.object.mode_set(mode="OBJECT")
bpy.context.scene.render.fps = FPS

# --- colour and texture (the Developer 2026-11-03: "color and texture it, with a basic livery system") -----------------
# Colour classes (one material each; the livery sets their colours: scripts/a6_livery.gd): primary (the main armour),
# secondary (the joints, the upper arms, the fins, the pod supports, the dorsal spike, the fists), dark (recesses,
# the guns), glow (the eyes, the bores). Decided per PLATE (the faces between sharp edges): every plate takes the
# class most of its area votes for by where it lies (no colour split across a plate).
CLASSES = ["primary", "secondary", "dark", "glow", "barrel"]


def region_class(p, part):
    q = Vector((abs(p.x), p.y, p.z))
    if part.startswith("upperarm") or part == "spine":
        return "secondary"
    if part.startswith("forearm"):
        if q.y < -3.6 and q.x > 7.2 and q.z < 14.6:  # the guns out of the gauntlet's front
            return "dark"
        if q.y < -2.4 and 7.0 < q.x < 9.6 and 11.2 < q.z < 14.6:  # the fist in the gauntlet's mouth
            return "secondary"
        return "primary"
    if part == "chest" or part.startswith("pod"):
        if q.x < 0.9 and q.z > 18.0 and q.y > -0.6:  # the dorsal spike
            return "secondary"
        if q.x > 2.2 and 16.0 < q.z < 19.2 and q.y < 1.2:  # the shoulder fins
            return "secondary"
        if 1.6 < q.x < 4.2 and 16.5 < q.z < 20.2 and q.y > -0.5:  # the pods' supports
            return "secondary"
        return "primary"
    if part.startswith("thigh"):
        return "secondary" if q.z > J["hip"].z - 0.4 else "primary"  # (the hip connector)
    if part.startswith("shin"):
        return "secondary" if q.z < J["ankle"].z + 0.7 else "primary"
    return "primary"


bm = bmesh.new()
bm.from_mesh(me_ob.data)
bm.faces.ensure_lookup_table()
comp = {}
n_ = 0
for f in bm.faces:
    if f.index in comp:
        continue
    st = [f]
    comp[f.index] = n_
    while st:
        a_ = st.pop()
        for e in a_.edges:
            if len(e.link_faces) != 2 or e.calc_face_angle(0.0) > math.radians(30.0):
                continue
            for g in e.link_faces:
                if g.index not in comp:
                    comp[g.index] = n_
                    st.append(g)
    n_ += 1
vg_of = {}
for v in me_ob.data.vertices:
    vg_of[v.index] = me_ob.vertex_groups[v.groups[0].group].name if v.groups else "chest"
# (the Developer's textured copy of the same mesh (art-inbox/mech/textured/: Meshy's texture on it): its paint read
# under each face (the nearest point on it, through its UVs) decides the class; without it, region_class's guesses)
TEXTURED = os.path.join(ROOT, "art-inbox", "mech", "textured", "Meshy_AI_Hornet_Warframe_20261103_texture_fbx",
                        "Meshy_AI_Hornet_Warframe_20261103_texture.fbx")


def paint_class(rgb):
    r, g, b_ = rgb
    mx_, mn = max(rgb), min(rgb)
    lum = 0.3 * r + 0.59 * g + 0.11 * b_
    if r > 0.45 and r - b_ > 0.25 and mx_ - mn > 0.25:
        return "glow"  # (the orange eyes, muzzles)
    if lum < 0.09:
        return "dark"
    if lum > 0.36:
        return "secondary"  # (the light cool grey)
    return "primary"  # (the dark charcoal-purple)


sampler = None
if os.path.exists(TEXTURED):
    from mathutils.bvhtree import BVHTree
    import numpy as np
    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=TEXTURED)
    hi_ob = [o for o in bpy.data.objects if o not in before and o.type == "MESH"][0]
    for o in [o for o in bpy.data.objects if o not in before and o is not hi_ob]:
        bpy.data.objects.remove(o)
    hm = hi_ob.data
    mw = hi_ob.matrix_world.copy()
    hv = [mw @ v.co for v in hm.vertices]
    hlo = Vector([min(v[k] for v in hv) for k in range(3)])
    hhi = Vector([max(v[k] for v in hv) for k in range(3)])
    hk = HEIGHT / (hhi.z - hlo.z)
    hv = [Vector(((v.x - (hlo.x + hhi.x) / 2) * hk, (v.y - (hlo.y + hhi.y) / 2) * hk, (v.z - hlo.z) * hk)) for v in hv]
    hb = bmesh.new()
    for v in hv:
        hb.verts.new(v)
    hb.verts.ensure_lookup_table()
    huv = hm.uv_layers.active.data
    tri_uv = []
    for p_ in hm.polygons:
        hb.faces.new([hb.verts[i] for i in p_.vertices])
        tri_uv.append([huv[li].uv.copy() for li in p_.loop_indices])
    hb.faces.ensure_lookup_table()
    tree = BVHTree.FromBMesh(hb)
    img = next((n.image for m in hm.materials if m and m.node_tree for n in m.node_tree.nodes if n.type == "TEX_IMAGE" and n.image), None)
    if img is None:
        img = bpy.data.images.load(TEXTURED.replace(".fbx", ".png"))
    W_, H_ = img.size
    PX = np.array(img.pixels[:], dtype=np.float32).reshape(H_, W_, img.channels)
    from mathutils.geometry import barycentric_transform

    def sampler(pt):
        loc, _n, fi, _d = tree.find_nearest(pt)
        if fi is None:
            return None
        f = hb.faces[fi]
        vs_ = [v.co for v in f.verts]
        uvs = tri_uv[fi]
        if len(vs_) > 3:
            vs_, uvs = vs_[:3], uvs[:3]
        uv = barycentric_transform(loc, vs_[0], vs_[1], vs_[2], uvs[0].to_3d(), uvs[1].to_3d(), uvs[2].to_3d())
        x = min(W_ - 1, max(0, int((uv.x % 1.0) * W_)))
        y = min(H_ - 1, max(0, int((uv.y % 1.0) * H_)))
        c = PX[y, x]
        return (float(c[0]), float(c[1]), float(c[2]))
    print("A6 TEXTURED: sampling %s (%dx%d)" % (os.path.basename(TEXTURED), W_, H_))
votes = {}
for f in bm.faces:
    if f.index in BARREL_IDX:
        continue
    vv = votes.setdefault(comp[f.index], {})
    rgb = sampler(f.calc_center_median()) if sampler else None
    k_ = paint_class(rgb) if rgb is not None else region_class(f.calc_center_median(), vg_of[f.verts[0].index])
    vv[k_] = vv.get(k_, 0.0) + f.calc_area()
cls = {}
for f in bm.faces:
    if f.index in BARREL_IDX:
        cls[f.index] = BARREL_IDX[f.index]
    else:
        vv = votes[comp[f.index]]
        cls[f.index] = max(vv, key=vv.get)
        if cls[f.index] == "glow" and vg_of[f.verts[0].index].startswith("forearm"):
            cls[f.index] = "dark"  # (the old muzzles' orange: gone with them, the Developer 2026-11-04)
for f in (bm.faces if sampler is None else []):  # (the eyes: the head's small forward plates, high on its face)
    c = f.calc_center_median()
    if vg_of[f.verts[0].index] == "head" and c.y < -1.6 and 16.0 < c.z < 16.9 and abs(c.x) > 0.25 and f.calc_area() < 0.08:
        cls[f.index] = "glow"
bm.free()
if sampler:
    hb.free()
    bpy.data.objects.remove(hi_ob)
mats = {}
LIVERY_DEFAULT = {"primary": (0.13, 0.11, 0.16), "secondary": (0.42, 0.44, 0.47), "dark": (0.05, 0.05, 0.06), "glow": (1.0, 0.5, 0.12), "barrel": (0.2, 0.2, 0.21)}
me_ob.data.materials.clear()
for c in CLASSES:
    m = bpy.data.materials.new("a6_" + c)
    m.use_nodes = True
    me_ob.data.materials.append(m)
    mats[c] = m
for poly in me_ob.data.polygons:
    poly.material_index = CLASSES.index(cls.get(poly.index, "primary"))
print("A6 COLOURS:", {c: sum(1 for p in me_ob.data.polygons if p.material_index == i) for i, c in enumerate(CLASSES)})

# the UVs (one shared atlas) and the bake: ambient occlusion (the recesses, the joints) and an edge mask (the plates'
# edges: worn paint), combined into one grey detail map the livery's colours multiply (A6_TEX px)
TEX = int(os.environ.get("A6_TEX", "512" if FAR else "2048"))  # (2048: the plating's panel lines readable up close)
bpy.context.view_layer.objects.active = me_ob
for o in bpy.context.scene.objects:
    o.select_set(o is me_ob)
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(55.0), island_margin=0.004, scale_to_bounds=False)
bpy.ops.uv.pack_islands(shape_method="CONCAVE", rotate=True, margin=0.002)  # (smart project left ~3/4 of the map empty)
bpy.ops.object.mode_set(mode="OBJECT")
BAKE = os.environ.get("A6_BAKE", "1") != "0"
PNG = os.path.join(os.path.dirname(OUT), "a6_detail%s.png" % SUFFIX)
os.makedirs(os.path.dirname(OUT), exist_ok=True)
if BAKE:
    import numpy as np
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 24
    sc.render.bake.margin = 4
    sc.world = bpy.data.worlds.new("w")
    sc.world.light_settings.distance = 1.2
    me_ob.modifiers["rig"].show_render = False  # (baked at rest)

    def bake_to(kind, setup=None):
        img = bpy.data.images.new("a6_" + kind, TEX, TEX, alpha=False, float_buffer=True)
        for m in mats.values():
            nt = m.node_tree
            if setup:
                setup(nt)
            tn = nt.nodes.new("ShaderNodeTexImage")
            tn.image = img
            nt.nodes.active = tn
        bpy.ops.object.bake(type=kind)
        return np.array(img.pixels[:], dtype=np.float32).reshape(TEX, TEX, 4)

    A = bake_to("AO")

    def edge_setup(nt):  # (the edge mask: how far a bevelled normal turns from the true one)
        out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
        em = nt.nodes.new("ShaderNodeEmission")
        bv = nt.nodes.new("ShaderNodeBevel")
        bv.inputs["Radius"].default_value = 0.12
        geo = nt.nodes.new("ShaderNodeNewGeometry")
        dp = nt.nodes.new("ShaderNodeVectorMath")
        dp.operation = "DOT_PRODUCT"
        nt.links.new(bv.outputs[0], dp.inputs[0])
        nt.links.new(geo.outputs["Normal"], dp.inputs[1])
        nt.links.new(dp.outputs["Value"], em.inputs["Color"])
        nt.links.new(em.outputs[0], out.inputs["Surface"])
    E = bake_to("EMIT", edge_setup)
    edge = np.clip((1.0 - E[..., 0]) * 6.0, 0.0, 1.0)

    rng = np.random.default_rng(7)
    grime = np.clip(rng.normal(1.0, 0.035, (TEX, TEX)), 0.85, 1.1)
    D = np.clip(0.85 * (0.35 + 0.65 * A[..., 0]) * grime + 0.24 * edge, 0.0, 1.0)  # (the surface itself: GPT's tile in the shader, below)
    D = np.where(D <= 0.0031308, D * 12.92, 1.055 * np.power(D, 1 / 2.4) - 0.055)
    out_img = bpy.data.images.new("a6_detail", TEX, TEX, alpha=False)
    px = np.ones((TEX, TEX, 4), dtype=np.float32)
    px[..., 0] = px[..., 1] = px[..., 2] = D
    out_img.pixels[:] = px.reshape(-1)
    out_img.filepath_raw = PNG
    out_img.file_format = "PNG"
    out_img.save()
    me_ob.modifiers["rig"].show_render = True
    print("A6 BAKE: %s" % PNG)
# the exported materials: the default livery's colour times the detail map (the game swaps the colours)
detail = bpy.data.images.load(PNG) if os.path.exists(PNG) else None
for c, m in mats.items():
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bs = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bs.inputs["Base Color"].default_value = LIVERY_DEFAULT[c] + (1.0,)
    bs.inputs["Roughness"].default_value = 0.7 if c != "dark" else 0.5
    bs.inputs["Metallic"].default_value = 0.0 if c in ("primary", "secondary") else 0.4
    if c == "glow":
        bs.inputs["Emission Color"].default_value = LIVERY_DEFAULT[c] + (1.0,)
        bs.inputs["Emission Strength"].default_value = 3.0
    elif detail is not None:
        tx = nt.nodes.new("ShaderNodeTexImage")
        tx.image = detail
        nt.links.new(tx.outputs["Color"], bs.inputs["Base Color"])  # (the game multiplies the livery's colour in)
    nt.links.new(bs.outputs[0], out.inputs["Surface"])

# the barrels' own UVs (their material tiles its own texture): round the axis (u) and along it (v, BARREL_TILE m a
# repeat); UV2 their heat line for the shader (see the wrist guns' note)
BARREL_TILE = 0.9
uv1 = me_ob.data.uv_layers.active
uv2 = me_ob.data.uv_layers.new(name="heat")  # (the barrels' heat line; everything else's plating projection)
bi = CLASSES.index("barrel")
# The plating's projection (2026-11-07, "proper GPT mech scale textures", "like with the a10"; shaders/a6_armour.gdshader tiles GPT's
# texture by it): UV2 on everything but the barrels is in metres, flat along the axis each PLATE (faces under 28 degrees of each other)
# mostly faces, so it rides with the plate as it's skinned; up stays up on the sides (the sea's streaks run down), and each plate starts
# somewhere of its own in the tile, so the plates read as separately weathered.
_pb = bmesh.new()
_pb.from_mesh(me_ob.data)
_pb.faces.ensure_lookup_table()
_seen_p = set()
_rng = __import__("random").Random(11)
plate_uv = {}
for _f0 in _pb.faces:
    if _f0.index in _seen_p:
        continue
    _seen_p.add(_f0.index)
    _members, _st = [], [_f0]
    while _st:
        _f = _st.pop()
        _members.append(_f)
        for _e in _f.edges:
            if len(_e.link_faces) == 2 and _e.calc_face_angle(0.0) < math.radians(28.0):
                for _g in _e.link_faces:
                    if _g.index not in _seen_p:
                        _seen_p.add(_g.index)
                        _st.append(_g)
    _n = sum((_f.normal * _f.calc_area() for _f in _members), Vector())
    _axis = max(range(3), key=lambda _a: abs(_n[_a]))
    _off = (_rng.random() * 12.0, _rng.random() * 12.0)
    for _f in _members:
        plate_uv[_f.index] = (_axis, _off)
_pb.free()
for poly in me_ob.data.polygons:
    if poly.material_index != bi:
        _axis, _off = plate_uv[poly.index]
        if abs(poly.normal[_axis]) < 0.62:  # (a face turned well away from its plate's axis would smear: its own)
            _axis = max(range(3), key=lambda _a: abs(poly.normal[_a]))
        for li in poly.loop_indices:
            q = me_ob.data.vertices[me_ob.data.loops[li].vertex_index].co
            _u, _v = {0: (q.y, q.z), 1: (q.x, q.z), 2: (q.x, q.y)}[_axis]
            uv2.data[li].uv = (_u + _off[0], _v + _off[1])
        continue
    pc = poly.center
    ax = min(GUN_AXES, key=lambda a: ((pc - a[0]) - a[1] * (pc - a[0]).dot(a[1])).length)
    a0, d, L, gun = ax
    for li in poly.loop_indices:
        q = me_ob.data.vertices[me_ob.data.loops[li].vertex_index].co - a0
        t = q.dot(d)
        rr = q - d * t
        ang = math.atan2(rr.z, rr.x) / (2 * math.pi) + 0.5
        uv1.data[li].uv = (ang, t / BARREL_TILE)
        uv2.data[li].uv = (max(0.0, min(1.0, t / L)), float(gun))

# --- out ----------------------------------------------------------------------------------------------------
os.makedirs(os.path.join(os.path.dirname(OUT), "src"), exist_ok=True)
open(os.path.join(os.path.dirname(OUT), "src", ".gdignore"), "a").close()
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(os.path.dirname(OUT), "src", "a6_wadatsumi%s.blend" % SUFFIX))
for o in bpy.context.scene.objects:
    o.select_set(o in (rig, me_ob))
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_animations=True,
                          export_animation_mode="NLA_TRACKS", export_skins=True, export_apply=False)
print("A6 WROTE %s (%d triangles, %d bones)" % (OUT, len(me_ob.data.polygons), len(arm_data.bones)))

# --- preview shots: the rest pose front / side / back, and the walk at four moments (side, quarter) ---------------
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
shots = next((a.split("=", 1)[1] for a in argv if a.startswith("--shots=")), "")
if shots:
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sh = sc.display.shading
    sh.light = "STUDIO"
    sh.color_type = "SINGLE"
    sh.single_color = (0.6, 0.6, 0.62)
    sh.show_cavity = True
    sh.background_type = "VIEWPORT"
    sh.background_color = (0.55, 0.55, 0.55)
    sc.render.resolution_x, sc.render.resolution_y = 600, 700
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 29.0
    os.makedirs(shots, exist_ok=True)
    tgt = Vector((0, 0, 12.5))

    def shot(name, d):
        cam.location = tgt + Vector(d).normalized() * 80
        cam.rotation_euler = (tgt - cam.location).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(shots, name + ".png")
        bpy.ops.render.render(write_still=True)
    for n, d in (("front", (0, -1, 0)), ("side", (1, 0, 0)), ("back", (0, 1, 0))):
        shot("rest_" + n, d)
    rig.animation_data.action = walk_act
    for i, f in enumerate((1, int(WALK_T * FPS * 0.25) + 1, int(WALK_T * FPS * 0.5) + 1, int(WALK_T * FPS * 0.75) + 1)):
        sc.frame_set(f)
        shot("walk%d_side" % i, (1, 0, 0))
        shot("walk%d_quarter" % i, (0.7, -0.7, 0.2))
