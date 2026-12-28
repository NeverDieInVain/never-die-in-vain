"""THE SUPPORT CARRY's poses (the Developer 2026-12-22: "can you pose the support carry a bit better"): two soldiers running a
wounded comrade out between them. Authored here on the TSFs' shared skeleton as Blender actions, on the game's own machines
(tools/support_carry/rig_dump.tscn writes them out), and written as turns the game lays on any TSF: scripts/carry_pose.gd.

  blender -b -P tools/blender/carry_poses.py -- <rigs dir> [--shots=<dir>] [--styles=f4,f4,f4] [--one] [--only=back,side] [--t=0]

Out: assets/anim/carry/carry.json, assets/anim/carry/src/carry_poses.blend.
Every bone points up with its x to the right and its z back: its own turn is the game's (degrees, Godot's axes: x + tips back /
swings a hanging limb forward, y + to the left, z + tips the top left / swings a hanging limb right). A clip loops over LOOP s.
The hands that hold are places on the other machine's chest (its own frame); the arm to them is the game's two-bone solve.
"""
import bpy, sys, os, json, math
from mathutils import Vector, Matrix, Euler, Quaternion

A = sys.argv[sys.argv.index("--") + 1:]
RIGS = A[0]
opt = dict(a[2:].split("=", 1) if "=" in a else (a[2:], "1") for a in A[1:])
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "anim", "carry")
STYLES = opt.get("styles", "f4,f4,f4").split(",")
LOOP, KEYS, FPS = 4.0, 16, 30
GAP = float(opt.get("gap", 9.5))  # (SupportCarry.GAP)
BONES = ["hips", "torso", "head", "arml", "armr", "forel", "forer", "thighl", "thighr", "shinl", "shinr", "footl", "footr", "unitl", "unitr", "padl", "padr"]
G2B = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))  # Godot's axes to Blender's

# ---- the poses -----------------------------------------------------------------------------------------------------------------
# Each part: (x, y, z) degrees, + optional sway: (x, y, z, phase 0..1) of a slow sine over the loop. Written for a carrier on the
# RIGHT of the carried machine (its left arm holds); "carrier_l" is its own pose, mirrored at the end, not a copy.
CLIPS = {
    # a carrier at full speed: the whole body over into the flight, leant in against the weight, the near shoulder down
    "carrier_r": {
        "hips": [(-21, 0, 5.0), (1.0, 0, 0.8, 0.0)], "torso": [(-3, 5, 6.0), (0.8, 0, 0.5, 0.1)], "head": [(17, -4, -8), (0.5, 1.0, 0, 0.3)],
        "thighl": [(-4, 0, 1), (2.0, 0, 0, 0.2)], "shinl": [(-30, 0, 0), (3.0, 0, 0, 0.3)], "footl": [(-24, 0, 0), (2.0, 0, 0, 0.4)],
        "thighr": [(14, 0, 4), (2.0, 0, 0, 0.55)], "shinr": [(-44, 0, 0), (3.0, 0, 0, 0.65)], "footr": [(-16, 0, 0), (2.0, 0, 0, 0.7)],
        "armr": [(8, 0, 9), (1.0, 0, 0, 0.2)], "forer": [(52, 0, -14), (1.0, 0, 0, 0.3)], "padl": [(-12, 0, 82)], "gun": [(-34, 14, 0)],
    },
    "carrier_l": {  # (as if on the right, mirrored below)
        "hips": [(-19, 0, 5.5), (1.0, 0, 0.8, 0.5)], "torso": [(-5, 7, 6.5), (0.8, 0, 0.5, 0.6)], "head": [(16, -10, -8), (0.5, 1.5, 0, 0.8)],
        "thighl": [(12, 0, 1), (2.0, 0, 0, 0.7)], "shinl": [(-52, 0, 0), (3.0, 0, 0, 0.8)], "footl": [(-10, 0, 0), (2.0, 0, 0, 0.9)],
        "thighr": [(-7, 0, 6), (2.0, 0, 0, 0.05)], "shinr": [(-20, 0, 0), (3.0, 0, 0, 0.15)], "footr": [(-30, 0, 0), (2.0, 0, 0, 0.2)],
        "armr": [(16, 0, 11), (1.0, 0, 0, 0.7)], "forer": [(40, 0, -18), (1.0, 0, 0, 0.8)], "padl": [(-12, 0, 82)], "gun": [(-42, 20, 0)],
    },
    # the same two hovering: nearly upright, the legs hanging under them
    "carrier_slow_r": {
        "hips": [(-6, 0, 3.5), (0.8, 0, 0.8, 0.0)], "torso": [(-4, 5, 4.5), (0.8, 0, 0.5, 0.1)], "head": [(6, -4, -5), (0.5, 1.0, 0, 0.3)],
        "thighl": [(6, 0, 1), (1.5, 0, 0, 0.2)], "shinl": [(-18, 0, 0), (2.0, 0, 0, 0.3)], "footl": [(-6, 0, 0), (2.0, 0, 0, 0.4)],
        "thighr": [(16, 0, 5), (1.5, 0, 0, 0.55)], "shinr": [(-30, 0, 0), (2.0, 0, 0, 0.65)], "footr": [(-2, 0, 0), (2.0, 0, 0, 0.7)],
        "armr": [(8, 0, 9), (1.0, 0, 0, 0.2)], "forer": [(50, 0, -14), (1.0, 0, 0, 0.3)], "padl": [(-12, 0, 82)], "gun": [(-38, 14, 0)],
    },
    "carrier_slow_l": {
        "hips": [(-5, 0, 4.0), (0.8, 0, 0.8, 0.5)], "torso": [(-6, 7, 5.0), (0.8, 0, 0.5, 0.6)], "head": [(6, -10, -5), (0.5, 1.5, 0, 0.8)],
        "thighl": [(18, 0, 1), (1.5, 0, 0, 0.7)], "shinl": [(-34, 0, 0), (2.0, 0, 0, 0.8)], "footl": [(0, 0, 0), (2.0, 0, 0, 0.9)],
        "thighr": [(4, 0, 6), (1.5, 0, 0, 0.05)], "shinr": [(-16, 0, 0), (2.0, 0, 0, 0.15)], "footr": [(-8, 0, 0), (2.0, 0, 0, 0.2)],
        "armr": [(16, 0, 11), (1.0, 0, 0, 0.7)], "forer": [(40, 0, -18), (1.0, 0, 0, 0.8)], "padl": [(-12, 0, 82)], "gun": [(-42, 20, 0)],
    },
    # carried between two: hung from the arms, the chest slumped over, the legs dragged along behind
    "carried_two": {
        "hips": [(-13, 3, -2.5), (1.5, 1.0, 1.0, 0.15)], "torso": [(-17, -2, -2.0), (1.5, 0, 0.8, 0.25)], "head": [(-26, 9, 7), (2.0, 1.0, 1.5, 0.4)],
        "thighl": [(-17, 0, -3), (3.0, 0, 1.0, 0.35)], "shinl": [(-34, 0, 0), (5.0, 0, 0, 0.5)], "footl": [(-38, 0, 5), (3.0, 0, 0, 0.6)],
        "thighr": [(2, 0, 4), (3.0, 0, 1.0, 0.7)], "shinr": [(-62, 0, 0), (6.0, 0, 0, 0.85)], "footr": [(-44, 0, -6), (3.0, 0, 0, 0.95)],
        "unitl": [(18, 0, 0)], "unitr": [(18, 0, 0)], "padl": [(34, 0, -26)], "padr": [(38, 0, 26)],
    },
    # carried by one, on its right: tipped onto it, the far side hanging
    "carried_one": {
        "hips": [(-13, 4, -8.0), (1.5, 1.0, 1.2, 0.15)], "torso": [(-15, -6, -6.0), (1.5, 0, 1.0, 0.25)], "head": [(-22, -6, -9), (2.0, 1.0, 1.5, 0.4)],
        "thighl": [(-19, 0, 0), (3.0, 0, 1.2, 0.35)], "shinl": [(-26, 0, 0), (5.0, 0, 0, 0.5)], "footl": [(-42, 0, 6), (3.0, 0, 0, 0.6)],
        "thighr": [(4, 0, 6), (3.0, 0, 1.0, 0.7)], "shinr": [(-66, 0, 0), (6.0, 0, 0, 0.85)], "footr": [(-42, 0, -4), (3.0, 0, 0, 0.95)],
        "arml": [(10, 0, -8), (3.0, 0, 2.0, 0.45)], "forel": [(14, 0, 4), (4.0, 0, 0, 0.55)], "gunl": [(-72, 0, 0), (3.0, 0, 0, 0.6)],
        "unitl": [(18, 0, 0)], "unitr": [(18, 0, 0)], "padr": [(38, 0, 30)],
    },
    # about to be set down: the feet brought under it, the knees soft
    "carried_down": {
        "hips": [(-4, 0, 0)], "torso": [(-12, 0, 0), (0.8, 0, 0.4, 0.2)], "head": [(-10, 0, 0)],
        "thighl": [(16, 0, -4)], "shinl": [(-26, 0, 0)], "footl": [(14, 0, 4)],
        "thighr": [(10, 0, 4)], "shinr": [(-18, 0, 0)], "footr": [(12, 0, -4)],
    },
}
# The hands, for a carrier on the right, in the held machine's chest frame (from the waist joint; x right, y up, z back):
HANDS = {
    # the carrier's near palm on the carried machine's back, beside its middle (each machine's back is its own depth)
    "back": {"at": (2.4, 2.5, 2.7), "hint": (0.5, -0.5, 1.0), "styles": {"f4": (2.7, 2.4, 3.4), "k89": (2.6, 2.6, 3.1), "f15": (2.8, 2.6, 3.7), "t94": (2.7, 2.7, 3.3)}},
    # the carried machine's palm: over the carrier's near shoulder and hanging down in front of its chest
    "neck": {"at": (-2.0, 2.7, -2.7), "hint": (0.0, 1.0, 0.35), "styles": {"f4": (-2.2, 3.2, -2.8), "k89": (-1.7, 2.6, -3.2), "f15": (-2.0, 2.6, -3.5), "t94": (-1.7, 2.8, -3.4)}},
}
PLACE = {"two": (0.0, -1.2, 0.3), "one": (0.1, -1.3, 0.3)}  # the carried machine from where it hangs level with them


def turn(clip, part, t):
    c = CLIPS[clip].get(part)
    if c is None:
        return None
    v = list(c[0])
    if len(c) > 1:
        s = c[1]
        k = math.sin(math.tau * (t - s[3]))
        v = [v[i] + s[i] * k for i in range(3)]
    return v


def euler_basis(v):  # Godot's Basis.from_euler (YXZ)
    x, y, z = (math.radians(a) for a in v)
    return Matrix.Rotation(y, 3, 'Y') @ Matrix.Rotation(x, 3, 'X') @ Matrix.Rotation(z, 3, 'Z')


def mirror_v(v):
    return [v[0], -v[1], -v[2]]


OTHER = {"l": "r", "r": "l"}


def pose_of(clip, t):
    """part -> degrees, the left carriers mirrored, the feet's gun."""
    out = {}
    for part in CLIPS[clip]:
        v = turn(clip, part, t)
        if clip.startswith("carrier") and clip.endswith("_l"):
            v = mirror_v(v)
            if part[-1] in "lr" and part not in ("pelvis",) and part[:-1] in ("arm", "fore", "thigh", "shin", "foot", "pad", "unit"):
                part = part[:-1] + OTHER[part[-1]]
        out[part] = v
    return out


# ---- the export ----------------------------------------------------------------------------------------------------------------
def export():
    d = {"_about": "Written by tools/blender/carry_poses.py: don't edit by hand. Turns in degrees, Godot's axes (YXZ); rows over a loop of `loop` s.",
         "loop": LOOP, "keys": KEYS, "hands": HANDS, "place": PLACE, "clips": {}}
    for c in CLIPS:
        rows = {}
        for k in range(KEYS):
            for part, v in pose_of(c, k / KEYS).items():
                rows.setdefault(part, []).append([round(x, 2) for x in v])
        d["clips"][c] = rows
    os.makedirs(OUT, exist_ok=True)
    json.dump(d, open(os.path.join(OUT, "carry.json"), "w"), separators=(",", ":"))


# ---- the machines --------------------------------------------------------------------------------------------------------------
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
sc.render.fps = FPS
sc.frame_start, sc.frame_end = 1, int(LOOP * FPS)


def figure(name, style, col):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(RIGS, style + ".glb"))
    new = [o for o in bpy.data.objects if o not in before]
    J = {}
    for o in new:
        n = o.name.split(".")[0]
        if n.startswith("J_"):
            J[n[2:]] = o
    bpy.context.view_layer.update()
    at = {k: J[k].matrix_world.translation.copy() for k in J}
    arm = bpy.data.armatures.new(name)
    ob = bpy.data.objects.new(name, arm)
    sc.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode='EDIT')
    par = {"torso": "hips", "head": "torso", "arml": "torso", "armr": "torso", "padl": "torso", "padr": "torso", "forel": "arml", "forer": "armr",
           "thighl": "hips", "thighr": "hips", "shinl": "thighl", "shinr": "thighr", "footl": "shinl", "footr": "shinr", "unitl": "hips", "unitr": "hips"}
    for k in BONES:
        if k in at:
            b = arm.edit_bones.new(k)
            b.head, b.tail = at[k], at[k] + Vector((0, 0, 1))
            b.align_roll(Vector((0, -1, 0)))
            if k in par and par[k] in arm.edit_bones:
                b.parent = arm.edit_bones[par[k]]
    bpy.ops.object.mode_set(mode='OBJECT')
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = col
    for o in new:
        if o.type != 'MESH':
            continue
        q = o
        while q is not None and not (q.name.startswith("J_") and q.name.split(".")[0][2:] in at):
            q = q.parent
        mw = o.matrix_world.copy()
        if q is None:
            continue
        bn = q.name.split(".")[0][2:]
        o.data = o.data.copy()
        o.data.materials.clear()
        o.data.materials.append(mat)
        o.parent = ob
        o.parent_type = 'BONE'
        o.parent_bone = bn
        o.matrix_parent_inverse = (ob.matrix_world @ arm.bones[bn].matrix_local @ Matrix.Translation((0, 1, 0))).inverted()
        o.matrix_basis = mw
    for o in new:
        if o.type != 'MESH':
            bpy.data.objects.remove(o)
    ob.animation_data_create()
    L = {"at": at, "elbow": (at["forel"] - at["arml"]).length, "ob": ob, "style": style}
    m = json.loads(os.environ.get("CARRY_GRIPS", "{}")).get(style, {"f4": 3.694, "k89": 3.3, "f15": 3.269, "t94": 3.515}.get(style, 3.4))
    L["grip"] = m
    return L


def g(v):  # Blender vector -> Godot's
    return Vector((v.x, v.z, -v.y))


def solve_arm(F, i, hand, hint):
    """MechModel.arm_ik: the palm to `hand` (the chest's frame)."""
    side = -1.0 if i == 0 else 1.0
    sh = g(F["at"]["arml" if i == 0 else "armr"]) - g(F["at"]["torso"])
    a, b = F["elbow"], F["grip"]
    to = hand - sh
    d = min(max(to.length, 0.5), a + b - 0.01)
    if to.length > d + 0.05:
        print("  REACH short by %.2f m (%s arm %d)" % (to.length - d, F["ob"].name, i))
    tn, hn = to.normalized(), hint.normalized()
    p = hn - tn * hn.dot(tn)
    p = p.normalized() if p.length > 0.01 else Vector((side, 0, 0))
    ca = max(-1.0, min(1.0, (a * a + d * d - b * b) / (2 * a * d)))
    u = (tn * ca + p * math.sqrt(1 - ca * ca)).normalized()
    gg = (sh + tn * d - (sh + u * a)).normalized()
    x = u.cross(gg)
    x = x.normalized() if x.length > 0.01 else Vector((1, 0, 0))

    def limb(dn, x):
        y = -dn
        x = (x - y * x.dot(y)).normalized()
        if x.x < 0:
            x = -x
        z = x.cross(y)
        return Matrix((x, y, z)).transposed()
    ab = limb(u, x)
    return ab, ab.transposed() @ limb(gg, x)


def setrot(F, part, m3, frame):
    b = F["ob"].pose.bones.get(part)
    if b is None:
        return
    b.rotation_mode = 'QUATERNION'
    b.rotation_quaternion = m3.to_quaternion()
    b.keyframe_insert("rotation_quaternion", frame=frame)


def torso_xf(F, P):
    """The chest in the machine's own frame (Godot's axes)."""
    hb = euler_basis(P["hips"])
    o = g(F["at"]["hips"])
    return hb @ euler_basis(P["torso"]), o + hb @ (g(F["at"]["torso"]) - o)


def lay(F, clip, t, frame, root, hold=None):
    P = pose_of(clip, t)
    for part, v in P.items():
        if part[:3] == "gun" or part[:4] == "unit":
            continue
        setrot(F, part, euler_basis(v), frame)
    return P


def scene_two(figs, one, t, frame, clips):
    """figs: carried, right carrier, left carrier (None with one)."""
    c, r, l = figs
    PC = lay(c, "carried_down" if clips == "down" else ("carried_one" if one else "carried_two"), t, frame, None)
    pl = Vector(PLACE["one" if one else "two"])
    roots = {0: pl, 1: Vector((GAP, 0, 0)), -1: Vector((-GAP, 0, 0))}
    c["ob"].location = G2B @ pl
    tb, to = torso_xf(c, PC)
    for s, F in ((1, r), (-1, l)):
        if F is None:
            continue
        F["ob"].location = G2B @ roots[s]
        P = lay(F, "carrier_%s%s" % ("slow_" if clips != "fast" else "", "r" if s > 0 else "l"), t, frame, None)
        wb, wo = torso_xf(F, P)
        mir = Vector((s, 1, 1))
        for (F1, b1, o1, r1, F2, b2, o2, r2, hand, i) in ((F, wb, wo, roots[s], c, tb, to, pl, "back", 0 if s > 0 else 1), (c, tb, to, pl, F, wb, wo, roots[s], "neck", 1 if s > 0 else 0)):
            h = HANDS[hand]
            at = Vector(h["styles"].get(F2["style"], h["at"])) * mir
            w = r2 + o2 + b2 @ at
            loc = b1.transposed() @ (w - r1 - o1)
            ab, fb = solve_arm(F1, i, loc, Vector(h["hint"]) * mir)
            k = "l" if i == 0 else "r"
            setrot(F1, "arm" + k, ab, frame)
            setrot(F1, "fore" + k, fb, frame)


export()
if RIGS != "-":
    one = "one" in opt
    figs = [figure("carried", STYLES[0], (0.86, 0.62, 0.3, 1)), figure("carrier_r", STYLES[1], (0.45, 0.58, 0.75, 1)), None if one else figure("carrier_l", STYLES[2], (0.55, 0.68, 0.52, 1))]
    for k in range(KEYS + 1):
        scene_two(figs, one, k / KEYS, 1 + round(k / KEYS * LOOP * FPS), opt.get("speed", "fast"))
    if opt.get("save"):
        os.makedirs(os.path.join(OUT, "src"), exist_ok=True)
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "src", "carry_poses.blend"), compress=True)
    if opt.get("shots"):
        os.makedirs(opt["shots"], exist_ok=True)
        cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
        sc.collection.objects.link(cam)
        sc.camera = cam
        cam.data.lens = 50
        sc.render.engine = 'BLENDER_WORKBENCH'
        sc.display.shading.light = 'STUDIO'
        sc.display.shading.show_cavity = True
        sc.display.shading.show_shadows = True
        sc.display.shading.color_type = 'MATERIAL'
        sc.render.resolution_x, sc.render.resolution_y = 800, 640
        sc.world = bpy.data.worlds.new("w")
        sc.display.shading.background_type = 'VIEWPORT'
        sc.display.shading.background_color = (0.75, 0.78, 0.82)
        V = {"back": (0, -40, 5), "front": (0, 40, 5), "side": (40, 0, 3), "quarter": (-26, 28, 12), "backq": (24, -30, 12)}
        sc.frame_set(1 + int(float(opt.get("t", "0")) * LOOP * FPS))
        for n, p in V.items():
            if "only" in opt and n not in opt["only"].split(","):
                continue
            look = Vector((0, 0, 9.5))
            cam.location = look + Vector((p[0], -(-p[1]) * -1 * -1 if False else p[1], p[2]))
            cam.rotation_euler = (look - cam.location).to_track_quat('-Z', 'Y').to_euler()
            sc.render.filepath = os.path.join(opt["shots"], n + ".png")
            bpy.ops.render.render(write_still=True)
