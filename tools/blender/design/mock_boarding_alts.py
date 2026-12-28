# Run: blender -b --python tools/blender/design/mock_boarding_alts.py -- <out dir> [A B C D T]
# Block-out mockups for docs/cockpit_access_eject_rescue.md section 2h (boarding alternatives, design only:
# nothing here goes in the game). The real Kagerou parts (assets/tsf/k89/k89_torso.glb: torso, hatch, head,
# arms, thighs, shins, feet), posed by a tiny FK rig on their own pivots into a "boarding kneel"; the cockpit
# block as MechModel._build_boarding draws it; the proposed panels / tread / hoist / rungs / ladder as plain
# boxes. Blender coordinates throughout (x right, y forward, z up); torso-frame points from Godot (x, y up,
# -z forward) go through tp().
import bpy, math, sys, os
from mathutils import Vector, Matrix

ARGS = sys.argv[sys.argv.index("--") + 1:]
OUT = ARGS[0]
WHICH = set(ARGS[1:]) or {"A", "B", "C", "D"}
GLB = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "assets", "tsf", "k89", "k89_torso.glb"))

RGB = {
    "fr": (0.32, 0.34, 0.38), "dk": (0.12, 0.13, 0.16), "hz": (0.95, 0.72, 0.1),
    "glow": (0.25, 1.0, 0.45), "pilot": (0.85, 0.45, 0.2), "mate": (0.25, 0.55, 0.95),
    "ladder": (0.75, 0.77, 0.8), "rail": (0.95, 0.2, 0.15), "ground": (0.42, 0.4, 0.34),
    "leg": (0.55, 0.57, 0.6), "void": (0.02, 0.02, 0.025), "cable": (0.1, 0.1, 0.1),
    "lamp": (1.0, 0.85, 0.5), "screen": (0.06, 0.09, 0.08),
}
C = {}

# --- the kneel (degrees; + swings the part's lower end forward). Left leg forward (knee up), right knee down.
KNEEL = {
    "lean": -5.0,        # the torso a touch forward over the knee (more lean closes a top-hinged hatch in world terms)
    "thigh_r": 95.0, "shin_r": -122.0, "foot_r": 27.0,
    "thigh_l": 12.0, "shin_l": -100.0, "foot_l": -78.0,
    "arm_r": 22.0, "fore_r": -8.0, "arm_l": 12.0, "fore_l": -10.0,
}
STAND = {k: 0.0 for k in KNEEL}

HINGE = (0, 4.3, -1.55)        # the hatch hinge, torso frame (Godot)
BLOCK_HOME = (0, 3.0, -0.3)    # the cockpit block's centre, home in the chest (torso frame)


def tg(v):  # Godot torso-frame point -> Blender torso-local
    return Vector((v[0], -v[2], v[1]))


def col(name, rgb):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.diffuse_color = (*rgb, 1)
    return m


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for k, v in RGB.items():
        C[k] = col(k, v)


REST = {}  # rig empties' rest world positions (pure translations)


def empty(loc, name, parent=None, rig=False):
    # rig=True: loc is the joint's REST WORLD position; it is stored relative to the parent joint.
    o = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(o)
    loc = Vector(loc)
    if rig:
        REST[o.name] = loc.copy()
        if parent is not None:
            loc = loc - REST[parent.name]
    o.location = loc
    if parent is not None:
        o.parent = parent
    return o


def box(size, loc, mat, parent=None, rot=(0, 0, 0), name="b"):
    # size (x, y, z) Blender; loc in the parent's frame (Blender axes); rot degrees about x, y, z.
    bpy.ops.mesh.primitive_cube_add(size=1)
    o = bpy.context.object
    o.name = name
    o.scale = size
    o.location = loc
    o.rotation_euler = tuple(math.radians(a) for a in rot)
    o.data.materials.append(C[mat])
    if parent is not None:
        o.parent = parent
    return o


def cyl(r, depth, loc, mat, parent=None, rot=(0, 0, 0), name="c", verts=12):
    bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=depth, vertices=verts)
    o = bpy.context.object
    o.name = name
    o.location = loc
    o.rotation_euler = tuple(math.radians(a) for a in rot)
    o.data.materials.append(C[mat])
    if parent is not None:
        o.parent = parent
    return o


def seg(a, b, r, mat, name="seg"):
    # a bar from world point a to world point b
    a, b = Vector(a), Vector(b)
    d = b - a
    o = cyl(r, d.length, (a + b) * 0.5, mat, name=name, verts=8)
    o.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
    return o


def attach(o, parent):
    mw = o.matrix_world.copy()
    o.parent = parent
    o.matrix_parent_inverse = parent.matrix_world.inverted()
    o.matrix_world = mw


# --- The Kagerou, rigged ----------------------------------------------------------------------------------
class Rig:
    pass


def build_body(pose, split_shield=False, hinge=HINGE):
    bpy.ops.import_scene.gltf(filepath=GLB)
    for o in list(bpy.data.objects):
        if o.type != "MESH" or o.name.startswith(("shield_", "fist")):
            bpy.data.objects.remove(o)
    for o in bpy.data.objects:
        n = o.name
        o.data.materials.clear()
        o.data.materials.append(C["hz"] if "hazard" in n else (C["dk"] if ("_dk" in n or "groove" in n or "slot" in n or "bay" in n)
                                else (C["glow"] if ("glow" in n or "intake" in n) else C["fr"] if "_fr" in n else C["leg"])))
    bpy.context.view_layer.update()
    # The bay's black backing plate behind the hatch (it stands for "the dark inside" today): off, so the
    # block itself shows when it stays home. (The eject tunnel's walls in the same object stay.)
    t = bpy.data.objects["torso_bay"]
    bpy.ops.object.select_all(action="DESELECT")
    t.select_set(True)
    bpy.context.view_layer.objects.active = t
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.separate(type="LOOSE")
    bpy.ops.object.mode_set(mode="OBJECT")
    for o in list(bpy.context.selected_objects):
        if min((o.matrix_world @ Vector(c)).y for c in o.bound_box) > 1.4:
            bpy.data.objects.remove(o)
    # The ribcage hull is solid where the block sits (MechModel slides the block out of it today): carve the
    # block's room out of it (x +-0.84, y 2.2..3.82, z -1.75..0.75 torso frame; behind it the eject tunnel
    # is already cut), so the block shows and the first-person shots see out.
    cut = box((1.68, 2.5, 1.62), tg((0, 3.01, -0.5)), "void", name="cut_block")
    cut.hide_render = True
    cut.display_type = "WIRE"
    for nm in ("torso_dk", "torso_fr", "torso_groove"):
        t = bpy.data.objects[nm]
        bpy.ops.object.select_all(action="DESELECT")
        t.select_set(True)
        bpy.context.view_layer.objects.active = t
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.remove_doubles(threshold=0.0005)
        bpy.ops.object.mode_set(mode="OBJECT")
        m = t.modifiers.new("cut", "BOOLEAN")
        m.operation, m.object, m.solver = "DIFFERENCE", cut, "EXACT"
        m.use_hole_tolerant = True
    shieldlo = []
    if split_shield:  # the V prow's fixed lower half as its own object (it is a hull inside torso_lt)
        t = bpy.data.objects["torso_lt"]
        bpy.ops.object.select_all(action="DESELECT")
        t.select_set(True)
        bpy.context.view_layer.objects.active = t
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.remove_doubles(threshold=0.0005)
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.separate(type="LOOSE")
        bpy.ops.object.mode_set(mode="OBJECT")
        for o in list(bpy.context.selected_objects):
            bb = [o.matrix_world @ Vector(c) for c in o.bound_box]
            xs, ys, zs = [p.x for p in bb], [p.y for p in bb], [p.z for p in bb]
            if min(ys) > 1.5 and min(zs) > 1.2 and max(zs) < 2.2 and max(abs(x) for x in xs) < 0.8:
                o.name = "shieldlo"
                shieldlo.append(o)
        print("SHIELDLO", [o.name for o in shieldlo])
    R = Rig()
    R.root = empty(Vector((0, 0, -0.9)), "root", rig=True)
    R.torso = empty(Vector((0, 0, -0.3)), "waist", R.root, rig=True)
    R.hatch = empty(tg(hinge), "hatch_pivot", R.torso, rig=True)
    R.head = empty(Vector((0, 0.35, 5.05)), "neck", R.torso, rig=True)
    R.flap = empty(tg((0, 2.13, -1.62)), "flap_pivot", R.torso, rig=True)  # B: the lower prow's top-rear edge
    j = {}
    for s, sx in (("l", -1), ("r", 1)):
        j["arm_" + s] = empty(Vector((sx * 3.0, 0, 3.9)), "sh_" + s, R.torso, rig=True)
        j["fore_" + s] = empty(Vector((sx * 3.0, 0, 0.5)), "el_" + s, j["arm_" + s], rig=True)
        j["hand_" + s] = empty(Vector((sx * 3.0, 0, -2.8)), "wr_" + s, j["fore_" + s], rig=True)
        j["tas_" + s] = empty(Vector((sx * 1.4, 0, -0.9)), "tas_" + s, R.root, rig=True)
        j["thigh_" + s] = empty(Vector((sx * 1.4, 0, -0.9)), "hip_" + s, R.root, rig=True)
        j["shin_" + s] = empty(Vector((sx * 1.4, 0, -5.3)), "knee_" + s, j["thigh_" + s], rig=True)
        j["foot_" + s] = empty(Vector((sx * 1.4, 0, -9.9)), "ankle_" + s, j["shin_" + s], rig=True)
    pmap = {"hatch_": R.hatch, "head_": R.head, "torso_": R.torso, "door_": R.torso, "hips_": R.root, "hipf_": R.root, "hipb_": R.root}
    for o in list(bpy.data.objects):
        if o.type != "MESH":
            continue
        n = o.name
        par = None
        if n.startswith("shieldlo"):
            par = R.flap
        if n.startswith("cut_"):
            par = R.torso
        for k, v in pmap.items():
            if n.startswith(k):
                par = v
        for s in ("l", "r"):
            for k, jn in (("arm", "arm_"), ("pad", "arm_"), ("fore", "fore_"), ("hand", "hand_"), ("tas", "tas_"), ("thigh", "thigh_"), ("shin", "shin_"), ("foot", "foot_")):
                if n.startswith(k + s + "_"):
                    par = j[jn + s]
        if par is None:
            par = R.torso
        o.parent = par
        o.matrix_parent_inverse = Matrix.Translation(-REST[par.name])
    R.j = j
    pose_body(R, pose)
    return R


def pose_body(R, pose):
    rx = lambda d: (math.radians(d), 0, 0)
    R.torso.rotation_euler = rx(pose["lean"])
    for s in ("l", "r"):
        R.j["thigh_" + s].rotation_euler = rx(pose["thigh_" + s])
        R.j["shin_" + s].rotation_euler = rx(pose["shin_" + s])
        R.j["foot_" + s].rotation_euler = rx(pose["foot_" + s])
        R.j["tas_" + s].rotation_euler = rx(min(pose["thigh_" + s] * 0.45, 40.0))
        R.j["arm_" + s].rotation_euler = rx(pose["arm_" + s] - pose["lean"])
        R.j["fore_" + s].rotation_euler = rx(pose["fore_" + s])
    R.head.rotation_euler = rx(-pose["lean"] * 0.6)
    bpy.context.view_layer.update()
    # drop it onto the ground (z 0)
    lo = 1e9
    dg = bpy.context.evaluated_depsgraph_get()
    for o in bpy.data.objects:
        if o.type == "MESH" and not o.name.startswith(("ground", "shieldlo")):
            m = o.matrix_world
            for v in o.data.vertices:
                lo = min(lo, (m @ v.co).z)
    R.root.location.z -= lo
    bpy.context.view_layer.update()


def tp(R, v):  # a Godot torso-frame point -> world
    return R.torso.matrix_world @ (tg(v) - REST["waist"])


def ground():
    box((120, 120, 0.2), (0, 0, -0.1), "ground", name="ground")


# --- the cockpit block (block frame: Godot axes, converted) ----------------------------------------------------
def cockpit_block(R, at=BLOCK_HOME, front_deg=0.0):
    # On the torso (a rig child), so it moves with the lean. Block frame = Godot axes, converted by tg().
    b = empty(tg(at), "block", R.torso, rig=True)
    bx = lambda size, pos, mat, par=b: box((size[0], size[2], size[1]), tg(pos), mat, par)
    bx((1.6, 0.2, 2.2), (0, -0.65, 0), "fr")          # floor
    for s in (-1, 1):
        bx((0.14, 1.5, 2.2), (s * 0.73, 0, 0), "fr")  # walls
    bx((1.6, 1.5, 0.14), (0, 0, 1.03), "fr")          # back
    bx((1.6, 0.14, 2.2), (0, 0.68, 0.0), "fr")        # roof
    bx((0.8, 0.9, 0.14), (0, -0.05, 0.6), "dk")       # the seat back
    bx((0.6, 0.12, 0.5), (0, -0.4, 0.3), "dk")        # the seat pan
    bx((1.3, 0.25, 0.25), (0, -0.45, -0.95), "dk")    # the sill / chin console
    bx((1.32, 0.06, 0.06), (0, -0.31, -1.08), "hz")   # the hazard lip
    for s in (-1, 1):
        bx((0.25, 0.35, 0.5), (s * 0.45, -0.35, -0.55), "dk")  # the side consoles
    # the front panel (main screen + brow + sill, section 2d): hinged at the brow, swings up and forward
    fh = empty(tg((0, 0.6, -1.05)), "front_hinge", b)
    box((1.3, 0.06, 1.0), tg((0, -0.52, 0.0)), "screen", fh)
    box((1.42, 0.14, 0.14), tg((0, 0, 0)), "dk", fh)
    fh.rotation_euler = (math.radians(front_deg), 0, 0)
    bpy.context.view_layer.update()
    return b


def W(e, p):  # a point in rig part e's REST torso frame (Godot coordinates) -> world
    return e.matrix_world @ (tg(p) - REST[e.name])


def L(e, p):  # a point in e's own local frame (Godot axes, e.g. the block frame) -> world
    return e.matrix_world @ tg(p)


def pbox(size, pos, mat, par, rot=(0, 0, 0)):
    # a box given in the REST torso frame (Godot: size w, h, d; pos), riding on rig part par
    o = box((size[0], size[2], size[1]), tg(pos), mat, rot=rot)
    o.parent = par
    o.matrix_parent_inverse = Matrix.Translation(-REST[par.name])
    return o


def pbar(a, b, r, mat, par):  # a round bar between two REST torso-frame points, riding on par
    a, b = tg(a), tg(b)
    d = b - a
    o = cyl(r, d.length, (a + b) * 0.5, mat, verts=8)
    o.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
    o.parent = par
    o.matrix_parent_inverse = Matrix.Translation(-REST[par.name])
    return o


# --- the pilot -------------------------------------------------------------------------------------------------
def person(pos, mat="pilot", yaw=0.0, pose="stand", name="pilot"):
    # A 1.7 m pilot in a fortified suit, feet at pos (world), facing +y turned by yaw (deg, about z).
    root = empty(Vector(pos), name)
    root.rotation_euler = (0, 0, math.radians(yaw))
    B = lambda s, l, rot=(0, 0, 0): box(s, l, mat, root, rot)
    if pose in ("stand", "stirrup", "climb", "hang"):
        if pose == "climb":
            B((0.13, 0.15, 0.85), (-0.11, 0, 0.425))
            B((0.13, 0.15, 0.45), (0.11, 0.12, 0.65), (35, 0, 0))
            B((0.13, 0.15, 0.45), (0.11, 0.2, 0.3), (-20, 0, 0))
        elif pose == "stirrup":  # one boot in the stirrup, the other leg trailing
            B((0.13, 0.15, 0.85), (-0.11, 0, 0.425))
            B((0.13, 0.15, 0.85), (0.11, -0.12, 0.47), (-14, 0, 0))
        else:
            for sx in (-0.11, 0.11):
                B((0.13, 0.15, 0.85), (sx, 0, 0.425))
        B((0.4, 0.22, 0.6), (0, 0, 1.15))
        B((0.22, 0.24, 0.25), (0, 0, 1.58))
        if pose == "stand":
            for sx in (-0.26, 0.26):
                B((0.1, 0.1, 0.6), (sx, 0.05, 1.15))
        else:  # hands up on the cable / the rungs
            for sx in (-0.12, 0.12):
                B((0.1, 0.1, 0.65), (sx, 0.12, 1.72), (15, 0, 0))
    elif pose == "crouch":  # ducking through a low opening, leaning in
        for sx in (-0.11, 0.11):
            B((0.13, 0.15, 0.5), (sx, -0.05, 0.25))
            B((0.13, 0.45, 0.14), (sx, 0.12, 0.5), (20, 0, 0))
        B((0.4, 0.6, 0.24), (0, 0.45, 0.85), (60, 0, 0))
        B((0.22, 0.25, 0.24), (0, 0.85, 1.05))
        for sx in (-0.26, 0.26):
            B((0.1, 0.55, 0.1), (sx, 0.75, 0.85), (10, 0, 0))
    elif pose == "sit":
        B((0.4, 0.22, 0.6), (0, 0, 0.3))
        B((0.22, 0.24, 0.25), (0, 0.02, 0.75))
        for sx in (-0.11, 0.11):
            B((0.13, 0.5, 0.15), (sx, 0.3, 0.05))
            B((0.13, 0.14, 0.5), (sx, 0.5, -0.2))
    return root


# --- render ----------------------------------------------------------------------------------------------------
def setup_render(res=(1280, 720)):
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "MATERIAL"
    sc.display.shading.show_shadows = True
    sc.display.shading.show_cavity = True
    sc.display.shading.show_object_outline = True
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.world = bpy.data.worlds.new("w")
    sc.display.shading.background_type = "VIEWPORT"
    sc.display.shading.background_color = (0.62, 0.68, 0.74)


def cam(pos, look, fov=40.0):
    c = bpy.data.cameras.new("cam")
    c.angle = math.radians(fov)
    c.clip_start = 0.05
    o = bpy.data.objects.new("cam", c)
    bpy.context.scene.collection.objects.link(o)
    o.location = Vector(pos)
    o.rotation_euler = (Vector(look) - Vector(pos)).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.camera = o
    return o


def shot(name):
    bpy.context.scene.render.filepath = os.path.join(OUT, name + ".png")
    bpy.ops.render.render(write_still=True)
    print("WROTE", name)


def scene(pose=KNEEL, split=False):
    reset()
    setup_render()
    R = build_body(pose, split)
    ground()
    return R


# Camera language (sheet A): a close three-quarter from front-left and above the chest; a wide from front-left
# at standing-eye height; a side elevation.
def cams(R):
    chest = tp(R, (0, 2.8, -1.6))
    return {
        "close": (chest + Vector((-6.5, 10.0, -0.6)), chest + Vector((0, 0, -1.4)), 45),
        "wide": (Vector((-18.0, 36.0, 5.0)), Vector((0, 2.0, 5.5)), 50),
        "side": (Vector((-40.0, 3.0, 6.0)), Vector((0, 1.0, 5.5)), 45),
        "low": (chest + Vector((-3.0, 6.0, -6.8)), chest + Vector((0, -0.3, -0.6)), 60),
    }


def view(R, key, name, **kw):
    c = cams(R)[key]
    cam(kw.get("pos", c[0]), kw.get("look", c[1]), kw.get("fov", c[2]))
    shot(name)


# ================================================================================================================
rad = math.radians


def to_torso(R, w):  # a world point -> the torso frame (Godot coordinates)
    m = R.torso.matrix_world @ Matrix.Translation(-REST["waist"])
    b = m.inverted() @ Vector(w)
    return Vector((b.x, b.z, -b.y))


def stirrup_rig(top, foot_z, rider=True, mat="pilot", out=0.3, pose="stirrup", yaw=180.0):
    # a plumb hoist cable from the pulley `top` (world) down to a stirrup at foot_z; the rider beside it,
    # facing the machine (yaw 180 = facing -y), hands up on the cable.
    top = Vector(top)
    bot = Vector((top.x, top.y, foot_z))
    seg(top, bot + Vector((0, 0, 0.45)), 0.025, "cable")
    box((0.34, 0.14, 0.05), bot + Vector((0, 0.0, 0.03)), "rail")          # the stirrup tread
    seg(bot + Vector((-0.17, 0, 0.05)), bot + Vector((0, 0, 0.45)), 0.015, "rail")
    seg(bot + Vector((0.17, 0, 0.05)), bot + Vector((0, 0, 0.45)), 0.015, "rail")
    box((0.16, 0.16, 0.24), top, "fr")                                       # the pulley block
    if rider:
        person(bot + Vector((0, out, 0.06)), mat, yaw, pose)
    return bot


# ---------------------------------------------------------------------------------------------------------------
# A: kneel; the hatch lifts only 65 deg (today 105); a tread in the lower prow's top folds out 35 deg to widen the
#    step; grab handles pop from the bay sides; a hoist pulley on the end of a short rail that telescopes 0.45 m
#    out of the hatch's lip; the block stays home; the 2d front panel lifts 80 deg in step with the hatch.
A_HATCH, A_PANEL = 65.0, 80.0


def a_build(open_k=1.0, nest=False):
    R = scene(KNEEL)
    k = open_k
    R.hatch.rotation_euler = (rad(A_HATCH * k), 0, 0)
    b = cockpit_block(R, BLOCK_HOME, A_PANEL * k)
    # the step: the lower prow's top (flat, 1 m deep) plus a 0.45 m tread flap at its front edge, stowed
    # down against the prow's front, swung up 35 deg short of level (it reads as a lip) -> level when out
    pbox((1.1, 0.06, 1.0), (0, 2.16, -2.12), "fr", R.torso)
    tp_ = empty(tg((0, 2.16, -2.62)), "tread_pivot", R.torso, rig=True)
    pbox((0.9, 0.06, 0.45), (0, 2.16, -2.85), "fr", tp_)
    pbox((0.9, 0.065, 0.06), (0, 2.165, -3.05), "hz", tp_)
    tp_.rotation_euler = (rad(-55.0 * (1.0 - k)), 0, 0)
    for sx in (-1, 1):  # grab handles out of the bay's side frames
        x0, x1, z1 = sx * 1.0, sx * (1.0 - 0.12 * k), -1.6 - 0.22 * k
        pbar((x0, 2.45, -1.6), (x1, 2.45, z1), 0.03, "hz", R.torso)
        pbar((x0, 3.35, -1.6), (x1, 3.35, z1), 0.03, "hz", R.torso)
        pbar((x1, 2.45, z1), (x1, 3.35, z1), 0.03, "hz", R.torso)
    # the hoist rail on the hatch's inner face; its last section telescopes out past the lip with the pulley
    pbar((0, 2.3, -1.33), (0, 3.95, -1.33), 0.05, "ladder", R.hatch)
    pbar((0, 2.3 - 0.3 * k, -1.33), (0, 2.4, -1.33), 0.04, "fr", R.hatch)
    bpy.context.view_layer.update()
    R.block = b
    R.step = W(R.torso, (0, 2.19, -2.4))
    R.pulley = W(R.hatch, (0, 2.3 - 0.3 * k, -1.2))
    return R


def scenes_A():
    R = a_build(0.0)
    person((-2.5, 14.0, 0), "pilot", 200)
    view(R, "wide", "a1_kneel_shut")
    R = a_build(1.0)
    print("A pulley", R.pulley, "step", R.step, "pulley above step", R.pulley.z - R.step.z, "out", R.pulley.y - R.step.y)
    view(R, "close", "a2_hatch65_step_out")
    R = a_build(1.0)
    stirrup_rig(R.pulley, 0.0)
    view(R, "wide", "a3_hoist_down_clip_in")
    R = a_build(1.0)
    stirrup_rig(R.pulley, 4.0)
    view(R, "side", "a4_riding_up_side")
    R = a_build(1.0)
    foot = R.pulley.z - 2.2  # the hoist stops with the hands just under the pulley: the step at the waist
    stirrup_rig(R.pulley, foot)
    print("A stirrup stops", R.step.z - foot, "below the step")
    view(R, "close", "a5_hoist_top_step_at_the_waist")
    R = a_build(1.0)
    stirrup_rig(R.pulley, foot, rider=False)
    person(R.step + Vector((0, 0.2, 0.0)), "pilot", 180, "crouch")
    view(R, "close", "a6_on_the_step_ducking_in")
    R = a_build(1.0)
    stirrup_rig(R.pulley, 3.2, mat="mate")
    cam(L(R.block, (0, -0.05, -1.2)), L(R.block, (0, -1.7, -2.7)), 95)  # leaning out over the sill (2d)
    shot("a7_fp_lean_to_the_sill_mate_coming_up")
    R = a_build(1.0)
    stirrup_rig(R.pulley, R.pulley.z - 2.2, rider=False)
    e = R.step + Vector((0, 0.35, 1.05))
    cam(e, L(R.block, (0, -0.1, 0.4)), 80)
    shot("a8_fp_from_the_step_into_the_seat")


# ---------------------------------------------------------------------------------------------------------------
# B: kneel leaning 20 deg forward (it is what makes a straight shaft fit: see the doc); the block backs on its
#    eject rails; the lower prow swings forward and up about its top-rear edge; the hatch cracks 15 deg to
#    clear the shaft's top; a hoist drum at the shaft's top lowers the cable straight down between the knees.
B_POSE = dict(KNEEL, lean=-20.0, arm_r=40.0, fore_r=-30.0)
B_FLAP, B_HATCH = 65.0, 15.0
B_MOUTH = (0, 1.3, -1.95)


def b_build(open_k=1.0):
    R = scene(B_POSE, True)
    k = open_k
    R.flap.rotation_euler = (rad(B_FLAP * k), 0, 0)
    R.hatch.rotation_euler = (rad(B_HATCH * k), 0, 0)
    bpy.context.view_layer.update()
    m = W(R.torso, B_MOUTH)
    top = m + Vector((0, 0, 2.95))
    R.pulley, R.mouth = top, m
    # where the line runs in the torso frame; the block backs until its front is 1.0 m behind it
    zs = [to_torso(R, m + Vector((0, 0, h))) for h in (0.0, 0.9, 1.8, 2.7)]
    print("B line in torso frame", [(round(p.y, 2), round(p.z, 2)) for p in zs])
    back = max(0.0, (to_torso(R, m + Vector((0, 0, 1.6))).z + 0.55) - (-1.4))
    R.back = back
    R.block = cockpit_block(R, (0, 3.0, -0.3 + back * k), 90.0 * k)
    if k > 0:  # the shaft: world-vertical dark walls round the line, a hazard frame at its mouth
        h0, h1, cy = m.z - 0.15, top.z + 0.2, m.y
        for sx in (-1, 1):
            box((0.06, 1.0, h1 - h0), (sx * 0.58, cy, (h0 + h1) * 0.5), "dk")
        fz = L(R.block, (0, -0.75, -1.1)).z  # (the rear wall only below the block's floor: above it, the block)
        box((1.2, 0.06, fz - h0), (0, cy - 0.5, (h0 + fz) * 0.5), "dk")
        box((1.2, 1.0, 0.06), (0, cy, h1), "dk")
        box((0.3, 0.05, 0.12), (0, cy - 0.47, h1 - 0.5), "lamp")  # a work lamp
        for sx in (-1, 1):
            box((0.08, 1.04, 0.08), (sx * 0.6, cy, h0), "hz")
        for dy in (-0.52, 0.52):
            box((1.24, 0.08, 0.08), (0, cy + dy, h0), "hz")
        box((0.5, 0.4, 0.3), (0, cy, top.z + 0.05), "fr")  # the drum
        # carve the shaft out of the ribcage (world box)
        cut = box((1.1, 0.95, h1 - h0 + 0.4), (0, cy, (h0 + h1) * 0.5), "void", name="cut_shaft")
        cut.hide_render = True
        cut.display_type = "WIRE"
        for o in bpy.data.objects:
            if o.name.startswith(("torso_dk", "torso_lt", "torso_fr")) and not o.name.startswith("shieldlo"):
                mm = o.modifiers.new("shaft", "BOOLEAN")
                mm.operation, mm.object, mm.solver = "DIFFERENCE", cut, "EXACT"
                mm.use_hole_tolerant = True
    bpy.context.view_layer.update()
    hf = [o for o in bpy.data.objects if o.name.startswith("hipf")][0]
    bb = [hf.matrix_world @ Vector(c) for c in hf.bound_box]
    print("B codpiece front y", round(max(p.y for p in bb), 2), "line y", round(m.y, 2), "mouth z", round(m.z, 2), "block back", round(back, 2))
    return R


def scenes_B():
    R = b_build(0.0)
    view(R, "low", "b1_kneel_shut_belly")
    R = b_build(1.0)
    view(R, "low", "b2_prow_flap_up_shaft_open")
    R = b_build(1.0)
    stirrup_rig(R.pulley, 0.0, out=0.0, yaw=90)
    view(R, "wide", "b3_hoist_down_under_the_chest")
    R = b_build(1.0)
    stirrup_rig(R.pulley, 3.0, out=0.0, yaw=90)
    view(R, "side", "b4_riding_up", pos=Vector((-9.0, 13.0, 1.8)), look=Vector((0, 2.0, 5.2)), fov=55)
    R = b_build(1.0)
    stirrup_rig(R.pulley, R.mouth.z - 1.1, out=0.0, yaw=90)
    view(R, "low", "b5_into_the_mouth")
    R = b_build(1.0)
    stirrup_rig(R.pulley, R.mouth.z - 0.2, mat="mate", out=0.0, yaw=0)
    cam(L(R.block, (0, -0.05, -1.0)), L(R.block, (0, -2.2, -1.5)), 95)
    shot("b6_fp_seat_mate_in_the_shaft")


# ---------------------------------------------------------------------------------------------------------------
# C: kneel (left knee down); fold-out rungs on the left thigh's front, grab bars on the tasset and stand-off
#    rungs on the ribcage's side; a flank door slides back 0.9 m; the block backs 1.2 m so the door opens on
#    the space in front of it (the block's walls stay shut: the interior is locked); the left arm forward.
C_POSE = dict(KNEEL, arm_l=62.0, fore_l=-30.0)


def c_build(open_k=1.0):
    R = scene(C_POSE)
    R.block = cockpit_block(R, (0, 3.0, -0.3 + 1.2 * open_k), 0.0)
    th, ts = R.j["thigh_l"], R.j["tas_l"]
    out = 0.22 * open_k + 0.01
    for k in range(6):  # U rungs on the thigh's front
        z = -1.9 - k * 0.55
        for xx in (-1.68, -1.12):
            pbar((xx, z, -1.2), (xx, z, -1.25 - out), 0.04, "ladder", th)
        pbar((-1.68, z, -1.25 - out), (-1.12, z, -1.25 - out), 0.04, "ladder", th)
    for zz in (-0.6, -1.3):  # grab bars on the tasset's outer face
        pbar((-3.2, zz, -0.5), (-3.2, zz, -1.2), 0.03, "ladder", ts)
    for y in (0.9, 1.4, 1.9):  # stand-off rungs on the ribcage's side (it flares out above them)
        hw = 0.9 + (1.75 - 0.9) * (y - 0.45) / (2.2 - 0.45)
        xo = -(hw + 0.05 + 0.3 * open_k)
        pbar((xo, y, -1.25), (xo, y, -0.55), 0.03, "ladder", R.torso)
        for zz in (-1.25, -0.55):
            pbar((-(hw - 0.1), y, zz), (xo, y, zz), 0.025, "ladder", R.torso)
    dz = 0.9 * open_k  # the flank door (the ribcage's side below the pauldron), sliding back
    pbox((0.1, 1.15, 0.95), (-2.12, 2.85, -0.95 + dz), "dk", R.torso)
    pbox((0.04, 1.2, 0.04), (-2.18, 2.85, -1.43 + dz), "hz", R.torso)
    if open_k > 0:  # the passage: from the door, inboard across the front of the backed-off block
        cut = box((2.4, 0.95, 1.1), tg((-1.25, 2.85, -0.95)), "void", name="cut_passage")
        cut.parent = R.torso
        cut.matrix_parent_inverse = Matrix.Translation(-REST[R.torso.name])
        cut.hide_render = True
        cut.display_type = "WIRE"
        for o in bpy.data.objects:
            if o.name.startswith(("torso_dk", "torso_fr", "torso_lt")):
                mm = o.modifiers.new("passage", "BOOLEAN")
                mm.operation, mm.object, mm.solver = "DIFFERENCE", cut, "EXACT"
                mm.use_hole_tolerant = True
        pbox((0.05, 1.0, 1.2), (-0.05, 2.85, -0.9), "void", R.torso)  # (the passage's far wall, at the centreline)
    bpy.context.view_layer.update()
    R.door = W(R.torso, (-2.2, 2.3, -0.95))
    R.knee = th.matrix_world @ (Vector((-1.4, 1.5, -5.6)) - REST[th.name])
    R.hip = th.matrix_world @ (Vector((-1.4, 1.5, -1.6)) - REST[th.name])
    return R


def scenes_C():
    R = c_build(1.0)
    view(R, "close", "c1_rungs_out_door_back", pos=W(R.torso, (-10.0, 1.5, 3.5)), look=W(R.torso, (-1.8, 0.5, -0.8)), fov=55)
    R = c_build(1.0)
    person(Vector((R.knee.x, R.knee.y + 0.45, 0)), "pilot", 180, "climb")
    view(R, "wide", "c2_foot_of_the_thigh")
    R = c_build(1.0)
    person(Vector((R.knee.x, R.knee.y + 0.45, 2.2)), "pilot", 180, "climb")
    view(R, "close", "c3_climbing_the_thigh", pos=W(R.torso, (-9.0, -1.0, -7.0)), look=W(R.torso, (-1.5, -3.0, -0.8)), fov=50)
    R = c_build(1.0)
    person(Vector((R.hip.x - 0.7, R.hip.y - 0.3, R.hip.z - 0.3)), "pilot", 135, "climb")
    view(R, "close", "c4_at_the_hip_grab_bars", pos=W(R.torso, (-8.0, 1.0, -6.0)), look=W(R.torso, (-1.8, -0.5, -0.8)), fov=50)
    R = c_build(1.0)
    dp = R.door
    person(Vector((dp.x - 0.45, dp.y, dp.z - 0.6)), "pilot", 90, "climb")
    view(R, "close", "c5_at_the_flank_door", pos=W(R.torso, (-7.5, 3.5, 3.0)), look=W(R.torso, (-2.0, 2.4, -0.9)), fov=50)
    R = c_build(1.0)
    view(R, "side", "c6_side_the_route")
    R = c_build(1.0)
    cam(W(R.torso, (-3.4, 3.2, -0.95)), W(R.torso, (0.0, 2.8, -0.6)), 75)
    shot("c7_fp_at_the_door")


# ---------------------------------------------------------------------------------------------------------------
# D: kneel; the hatch lifts 65 deg (as A: the block home, the panel 80); a rung ladder nested flat on the hatch's
#    inner face drops out, hooks over the sill (the lower prow's top) and telescopes to the ground; you climb.
D_SECT, D_N = 2.4, 4


def ladder_world(top, length, nsect=D_N):
    top = Vector(top)
    for k in range(nsect):
        w = 0.56 - 0.03 * k
        z1 = top.z - (length - D_SECT) * k / (nsect - 1)
        z0 = z1 - D_SECT
        for sx in (-1, 1):
            box((0.06, 0.06, D_SECT), (top.x + sx * w * 0.5, top.y, (z0 + z1) * 0.5), "ladder" if k % 2 == 0 else "fr")
        for r in range(8):
            box((w, 0.04, 0.04), (top.x, top.y, z1 - 0.15 - r * 0.3), "ladder")
    box((0.62, 0.45, 0.05), (top.x, top.y - 0.22, top.z + 0.02), "hz")  # the hook over the sill


def d_build(open_k=1.0, ladder_k=1.0, nest=False):
    R = scene(KNEEL)
    R.hatch.rotation_euler = (rad(A_HATCH * open_k), 0, 0)
    R.block = cockpit_block(R, BLOCK_HOME, A_PANEL * open_k)
    if nest:  # the ladder nest on the hatch's inner face
        for sx in (-1, 1):
            pbar((sx * 0.28, 2.4, -1.36), (sx * 0.28, 4.15, -1.36), 0.035, "ladder", R.hatch)
        for k in range(6):
            pbar((-0.28, 2.5 + k * 0.3, -1.36), (0.28, 2.5 + k * 0.3, -1.36), 0.025, "ladder", R.hatch)
    bpy.context.view_layer.update()
    R.sill = W(R.torso, (0, 2.15, -2.5))
    R.ladder_top = R.sill + Vector((0, 0.25, 0.0))
    if ladder_k > 0:
        ladder_world(R.ladder_top, D_SECT + (R.ladder_top.z - D_SECT) * ladder_k)
    return R


def scenes_D():
    R = d_build(1.0, 0.0, nest=True)
    view(R, "low", "d1_hatch65_ladder_nest")
    R = d_build(1.0, 0.3)
    view(R, "close", "d2_ladder_hooked_dropping")
    R = d_build(1.0, 1.0)
    person(Vector((0, R.ladder_top.y + 0.35, 0)), "pilot", 180, "climb")
    view(R, "wide", "d3_ladder_down_pilot_at_foot")
    R = d_build(1.0, 1.0)
    person(Vector((0, R.ladder_top.y + 0.35, 3.6)), "pilot", 180, "climb")
    view(R, "side", "d4_climbing_side")
    R = d_build(1.0, 1.0)
    person(Vector((0, R.ladder_top.y + 0.3, R.ladder_top.z - 1.0)), "pilot", 180, "climb")
    view(R, "close", "d5_at_the_sill")
    R = d_build(1.0, 1.0)
    person(Vector((0, R.ladder_top.y + 0.35, 2.4)), "mate", 180, "climb")
    cam(L(R.block, (0, -0.05, -1.2)), L(R.block, (0, -2.3, -2.4)), 90)
    shot("d6_fp_lean_to_the_sill_ladder")


if "T" in WHICH:
    scene(KNEEL)
for k_, f_ in (("A", "scenes_A"), ("B", "scenes_B"), ("C", "scenes_C"), ("D", "scenes_D")):
    if k_ in WHICH:
        globals()[f_]()


