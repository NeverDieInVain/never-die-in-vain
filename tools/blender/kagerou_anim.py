"""The new Kagerou's walk and run, computed on the new skeleton (the Developer 2026-11-10: "start work on animating the new skeleton, a walk and a proper run, not a weird fast walk, a proper vaguely human like run").

Reads kagerou_skeleton.json only; writes assets/tsf/lore/kagerou_anim.glb (the armature and its two actions, no meshes), kagerou_anim.json (speed, cycle) and src/kagerou_anim.blend.
In place: the body stays over the origin and the game moves it at "speed" m/s, so the planted feet do not slide.

  blender -b -P tools/blender/kagerou_anim.py
  blender -b -P tools/blender/kagerou_anim.py -- --preview <folder> [--gif]     (also poses the frame and casing glbs and renders; saves nothing to the project)

How the legs work. A stance leg is planted: the foot is rigid and rolls heel, flat, toe about its sole, its ankle solved from that, the knee from two-bone IK. A swing leg is hip and knee angles through a few keys, joined smoothly to the stance leg at both ends, which is what gives the run its heel-to-backside recovery and knee drive.
"""
import json
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "tsf", "lore")
K = json.load(open(os.path.join(OUT, "kagerou_skeleton.json")))
FPS = 30

# the sole, from the foot's shape table once shrunk: where the heel and the ball meet the ground, forward of the ankle
HEEL_Y, TOE_Y = -1.46, 3.9  # (the toe pivot right at the tip: the foot is one rigid piece, so any further back and the tip would dig in)

GAITS = {
    "walk": {
        "cycle": 2.0, "speed": 8.0, "duty": 0.62, "s0": 0.42, "foot_x": 1.9,
        "hip_z": 10.25, "bob": 0.2, "bob_sign": 1.0, "sway": 0.3, "yaw": 6.0, "roll": 3.0, "lean": 2.0,
        "chest_yaw": -5.0, "spine_lean": 0.0, "head_keep": 0.8,
        "on": 16.0, "heel_end": 0.1, "off": -32.0, "off_start": 0.55,
        "hip_keys": [(0.33, 3.0), (0.66, 26.0)], "knee_keys": [(0.33, 66.0), (0.66, 36.0)],
        "foot_keys": [(0.35, -16.0), (0.7, 6.0)], "foot_t0": 40.0,
        "arm": 17.0, "arm_bias": 2.0, "elbow": 20.0, "elbow_swing": 9.0, "arm_in": 0.0, "elbow_in": 8.0, "shrug": 0.0,
    },
    # flight twice a cycle: each foot down for only 36% of it
    "run": {
        "cycle": 35.0 / FPS, "speed": 25.0, "duty": 0.36, "s0": 0.28, "foot_x": 1.7,
        "hip_z": 10.0, "bob": 0.3, "bob_sign": -1.0, "sway": 0.12, "yaw": 11.0, "roll": 3.5, "lean": 7.0,
        "chest_yaw": -9.0, "spine_lean": 3.0, "head_keep": 0.75,
        "on": 6.0, "heel_end": 0.1, "off": -42.0, "off_start": 0.32,
        "hip_keys": [(0.25, -6.0), (0.5, 38.0), (0.76, 60.0)], "knee_keys": [(0.25, 98.0), (0.5, 128.0), (0.76, 74.0)],
        "foot_keys": [(0.3, -72.0), (0.6, -28.0), (0.85, 8.0)], "foot_t0": -90.0,
        "arm": 36.0, "arm_bias": 8.0, "elbow": 95.0, "elbow_swing": 14.0, "arm_in": 4.0, "elbow_in": 16.0, "shrug": 3.0,
    },
}


# carrying a gun in each hand (the Developer 2026-11-10: "give him guns in two hands and lets see the walk and run"): the same legs, the arms held up and pumping less, the gun following the forearm
GAITS["walk_armed"] = dict(GAITS["walk"], gun=True, gun_damp=0.6, gun_pitch=-6.0, arm=7.0, arm_bias=14.0, elbow=70.0, elbow_swing=4.0, arm_in=4.0, elbow_in=6.0)
GAITS["run_armed"] = dict(GAITS["run"], gun=True, gun_damp=0.45, gun_pitch=-8.0, arm=20.0, arm_bias=12.0, elbow=85.0, elbow_swing=8.0, arm_in=5.0, elbow_in=8.0)
GRIP_ALONG_HAND = 0.55  # where the gun's origin (its grip) sits, down the hand from the wrist
RIFLE_SCALE = 0.62  # (MechModel.RIFLE_MESH_SCALE)


def lean(p):
    s = K["stand"]
    a = math.radians(s["deg"])
    dy, dz = p[1] - s["y"], p[2] - s["z"]
    return (p[0], s["y"] + dy * math.cos(a) + dz * math.sin(a), s["z"] + dz * math.cos(a) - dy * math.sin(a))


def B(p):
    return Vector((p[0], -p[2], p[1]))


def joint(name, side=1):
    if name in K["side"]:
        x, y, z = K["side"][name]
        q = (x * side, y, z)
        return B(q) if name in ("ankle", "ball") else B(lean(q))
    return B(lean(K["centre"][name]))


def Rx(d):
    return Matrix.Rotation(math.radians(d), 3, "X")


def Ry(d):
    return Matrix.Rotation(math.radians(d), 3, "Y")


def Rz(d):
    return Matrix.Rotation(math.radians(d), 3, "Z")


def smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3.0 - 2.0 * t)


def spline(keys, t0, t1, u):
    """Cubic through (u, value) keys, with the slopes t0 and t1 at the two ends."""
    n = len(keys)
    m = [t0] + [(keys[i + 1][1] - keys[i - 1][1]) / (keys[i + 1][0] - keys[i - 1][0]) for i in range(1, n - 1)] + [t1]
    for i in range(n - 1):
        if u <= keys[i + 1][0] or i == n - 2:
            h = keys[i + 1][0] - keys[i][0]
            t = (u - keys[i][0]) / h
            a, b = keys[i][1], keys[i + 1][1]
            return (2 * t ** 3 - 3 * t ** 2 + 1) * a + (t ** 3 - 2 * t ** 2 + t) * h * m[i] + (-2 * t ** 3 + 3 * t ** 2) * b + (t ** 3 - t ** 2) * h * m[i + 1]


def frame_of(n_axis, d):
    return Matrix((n_axis, d, n_axis.cross(d))).transposed()


FWD = Vector((0, 1, 0))
KNEE_GUARD_FOLLOW = 0.18  # how much of the knee's bend the guard takes


class Gait:
    def __init__(self, g):
        self.g = g
        self.N = int(round(g["cycle"] * FPS))
        self.T = self.N / float(FPS)
        self.span = g["duty"] * g["speed"] * self.T
        self.pelvis0 = joint("pelvis")
        self.hipz0 = joint("hip").z
        self.hipy0 = joint("hip").y
        self.stretched = 0
        self.low = 99.0

    # ---- the body
    def body(self, ph):
        g = self.g
        mid = g["duty"] * 0.45  # the stance foot's mid point
        z = g["hip_z"] + g["bob"] * g["bob_sign"] * math.cos(4 * math.pi * (ph - mid))
        x = g["sway"] * math.cos(2 * math.pi * (ph - mid))
        p = Vector((x, self.pelvis0.y, self.pelvis0.z + (z - self.hipz0)))
        yaw = g["yaw"] * math.cos(2 * math.pi * ph)
        roll = -g["roll"] * math.cos(2 * math.pi * (ph - mid))
        Dr = Rz(yaw) @ Rx(-g["lean"]) @ Ry(roll)
        return p, Dr

    def hip_at(self, ph, side):
        p, Dr = self.body(ph)
        return p + Dr @ (joint("hip", side) - self.pelvis0), p, Dr

    # ---- a planted foot
    def theta(self, s):
        g = self.g
        if s < g["heel_end"]:
            return g["on"] * (1.0 - smooth(s / g["heel_end"]))
        if s > g["off_start"]:
            return g["off"] * ((s - g["off_start"]) / (1.0 - g["off_start"])) ** 1.6
        return 0.0

    def stance_ankle(self, s, side):
        th = self.theta(s)
        py = HEEL_Y if th > 0 else TOE_Y
        G = self.hipy0 + self.span * (self.g["s0"] - s)
        return Vector((side * self.g["foot_x"], G + py, 0.0)) + Rx(th) @ Vector((0.0, -py, joint("ankle").z)), th

    def ik(self, H, A, side):
        L1 = (joint("knee", side) - joint("hip", side)).length
        L2 = (joint("ankle", side) - joint("knee", side)).length
        v = A - H
        d = v.length
        mx = L1 + L2 - 0.002
        if d > mx:
            self.stretched += 1
            d = mx
            A = H + v.normalized() * d
        u = v.normalized()
        pole = Vector((side * 0.08, 1.0, 0.0))
        m = (pole - u * pole.dot(u)).normalized()
        cosa = max(-1.0, min(1.0, (L1 * L1 + d * d - L2 * L2) / (2 * L1 * d)))
        a = math.acos(cosa)
        Kn = H + u * (L1 * math.cos(a)) + m * (L1 * math.sin(a))
        return Kn, A, u.cross(m).normalized()

    def angles(self, H, Kn, A):
        t, s = (Kn - H).normalized(), (A - Kn).normalized()
        return math.degrees(math.atan2(t.y, -t.z)), math.degrees(math.atan2(t.y, -t.z) - math.atan2(s.y, -s.z))

    def stance_angles(self, s, side, off):
        ph = (s * self.g["duty"] - off) % 1.0
        H, _, _ = self.hip_at(ph, side)
        A, _ = self.stance_ankle(s, side)
        Kn, A, _ = self.ik(H, A, side)
        return self.angles(H, Kn, A)

    def leg(self, ph, side):
        g = self.g
        off = 0.0 if side > 0 else 0.5
        ps = (ph + off) % 1.0
        H, _, _ = self.hip_at(ph, side)
        if ps < g["duty"]:
            s = ps / g["duty"]
            A, th = self.stance_ankle(s, side)
        else:
            u = (ps - g["duty"]) / (1.0 - g["duty"])
            e = 0.01
            a0 = self.stance_angles(1.0 - e, side, off)
            a00 = self.stance_angles(1.0 - 2 * e, side, off)
            b0 = self.stance_angles(e, side, off)
            b1 = self.stance_angles(2 * e, side, off)
            scale = (1.0 - g["duty"]) / (e * g["duty"])
            hip = spline([(0.0, a0[0])] + g["hip_keys"] + [(1.0, b0[0])], (a0[0] - a00[0]) * scale, (b1[0] - b0[0]) * scale, u)
            knee = spline([(0.0, a0[1])] + g["knee_keys"] + [(1.0, b0[1])], (a0[1] - a00[1]) * scale, (b1[1] - b0[1]) * scale, u)
            L1 = (joint("knee", side) - joint("hip", side)).length
            L2 = (joint("ankle", side) - joint("knee", side)).length
            r1, r2 = math.radians(hip), math.radians(hip - knee)
            A = Vector((side * g["foot_x"], H.y + L1 * math.sin(r1) + L2 * math.sin(r2), H.z - L1 * math.cos(r1) - L2 * math.cos(r2)))
            A0, th0 = self.stance_ankle(1.0 - 1e-4, side)
            A1, th1 = self.stance_ankle(1e-4, side)
            th = spline([(0.0, th0)] + g["foot_keys"] + [(1.0, th1)], g["foot_t0"], 0.0, u)
        Kn, A, n = self.ik(H, A, side)
        R = Rx(th)
        for y, z in ((HEEL_Y, 0.0), (TOE_Y, 0.0), (4.1, 0.2), (0.5, 0.0)):
            self.low = min(self.low, (A + R @ Vector((0.0, y, z - joint("ankle").z))).z)
        return H, Kn, A, n, th

    # ---- every bone: (world rotation from rest, where its head is)
    def pose(self, ph):
        g = self.g
        out = {}
        pel, Dr = self.body(ph)
        P0 = self.pelvis0
        out["root"] = (Dr, pel)
        twist = math.cos(2 * math.pi * ph)
        Ds = Rz(g["yaw"] * twist * 0.3 + g["chest_yaw"] * twist * 0.3) @ Rx(-g["lean"] - g["spine_lean"] * 0.5)
        waist0 = joint("waist")
        collar0 = joint("collar")
        waist = pel + Ds @ Vector(waist0 - P0) if False else pel + Dr @ Vector((0, 0, 0)) + Ds @ (waist0 - P0)
        out["spine"] = (Ds, pel)
        Dc = Rz(g["chest_yaw"] * twist) @ Rx(-g["lean"] - g["spine_lean"]) @ Ry(g["roll"] * 0.5 * math.cos(2 * math.pi * (ph - g["duty"] * 0.45)))
        out["chest"] = (Dc, waist)
        collar = waist + Dc @ (collar0 - waist0)
        keep = g["head_keep"]
        Dh = Rz(g["chest_yaw"] * twist * (1.0 - keep)) @ Rx(-(g["lean"] + g["spine_lean"]) * (1.0 - keep))
        out["head"] = (Dh, collar)
        for side, tag in ((1, ".R"), (-1, ".L")):
            off = 0.0 if side > 0 else 0.5
            H, Kn, A, n, th = self.leg(ph, side)
            out["hip" + tag] = (Dr, pel)
            d0 = (joint("knee", side) - joint("hip", side)).normalized()
            n0 = d0.cross(FWD).normalized()
            d1 = (Kn - H).normalized()
            Dt = frame_of(n, d1) @ frame_of(n0, d0).inverted()
            out["thigh" + tag] = (Dt, H)
            d0s = (joint("ankle", side) - joint("knee", side)).normalized()
            n0s = d0s.cross(FWD).normalized()
            ds = (A - Kn).normalized()
            n2 = (n - ds * n.dot(ds)).normalized()
            out["shin" + tag] = (frame_of(n2, ds) @ frame_of(n0s, d0s).inverted(), Kn)
            out["foot" + tag] = (Rx(th), A)
            # the knee guard stays with the thigh and only turns part way with the shin (the Developer 2026-11-10: "the kneecap things look awful"): fixed to the shin, its long upper blade swung out from the bent leg like a wing
            out["kneeg" + tag] = (Dt.to_quaternion().slerp(out["shin" + tag][0].to_quaternion(), KNEE_GUARD_FOLLOW).to_matrix(), Kn)
            # the hip plate rides up with the thigh, about the hip joint, at half its swing
            pitch = math.degrees(math.atan2(d1.y, -d1.z))
            out["gird" + tag] = (Dr @ Rx(max(-6.0, min(32.0, pitch * 0.5))), H)
            # the arm, opposite its own leg
            cr0 = joint("clav_root", side)
            sh0 = joint("shoulder", side)
            el0 = joint("elbow", side)
            wr0 = joint("wrist", side)
            cr = waist + Dc @ (cr0 - waist0)
            Dcl = Dc
            if g["shrug"]:
                Dcl = Dc @ Matrix.Rotation(math.radians(g["shrug"] * side * math.cos(2 * math.pi * (ph + off))), 3, Vector((0, 1, 0)))
            out["clavicle" + tag] = (Dcl, cr)
            sh = cr + Dcl @ (sh0 - cr0)
            sw = math.cos(2 * math.pi * (ph + off - 0.5))  # +1 when this arm is furthest forward
            Du = Dcl @ Rx(g["arm_bias"] + g["arm"] * sw) @ Ry(side * -g["arm_in"])
            out["upper_arm" + tag] = (Du, sh)
            el = sh + Du @ (el0 - sh0)
            a = math.radians(g["elbow_in"])
            axis = Vector((math.cos(a), side * math.sin(a), 0.0))
            Df = Du @ Matrix.Rotation(math.radians(g["elbow"] + g["elbow_swing"] * sw), 3, axis)
            out["forearm" + tag] = (Df, el)
            wr = el + Df @ (wr0 - el0)
            d_h = (joint("hand_tip", side) - wr0).normalized()
            if g.get("gun"):
                pitch_g = (g["arm_bias"] + g["arm"] * sw + g["elbow"] + g["elbow_swing"] * sw - 90.0) * g["gun_damp"] + g["gun_pitch"]
                Rg = Rz(g["chest_yaw"] * twist) @ Rx(pitch_g)
                Dhand = Rg @ d_h.rotation_difference(Vector((0, 0, -1))).to_matrix()
            else:
                Rg, Dhand = Df, Df
            out["hand" + tag] = (Dhand, wr)
            out["gun" + tag] = (Rg, wr + Dhand @ (d_h * GRIP_ALONG_HAND))
        return out


# ---- the armature, one root over the skeleton's own bones and a bone for each hip plate
PARENTS = {}


def build_armature():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    arm = bpy.data.armatures.new("kagerou_anim")
    ob = bpy.data.objects.new("kagerou_anim", arm)
    bpy.context.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode="EDIT")
    made = {}

    def add(name, a, b, parent):
        e = arm.edit_bones.new(name)
        e.head, e.tail = a, b
        e.use_connect = False
        if parent:
            e.parent = made[parent]
        made[name] = e
        PARENTS[name] = parent

    p = joint("pelvis")
    add("root", p, p + Vector((0, 0, -1.0)), None)
    add("spine", p, joint("waist"), "root")
    add("chest", joint("waist"), joint("collar"), "spine")
    add("head", joint("collar"), joint("head_top") if False else B(lean(K["centre"]["head_top"])), "chest")
    for side, tag in ((1, ".R"), (-1, ".L")):
        add("clavicle" + tag, joint("clav_root", side), joint("shoulder", side), "chest")
        add("upper_arm" + tag, joint("shoulder", side), joint("elbow", side), "clavicle" + tag)
        add("forearm" + tag, joint("elbow", side), joint("wrist", side), "upper_arm" + tag)
        add("hand" + tag, joint("wrist", side), joint("hand_tip", side), "forearm" + tag)
        add("hip" + tag, p, joint("hip", side), "root")
        add("gird" + tag, joint("hip", side), joint("hip", side) + Vector((0, 0, -1.5)), "root")
        add("thigh" + tag, joint("hip", side), joint("knee", side), "hip" + tag)
        add("shin" + tag, joint("knee", side), joint("ankle", side), "thigh" + tag)
        add("foot" + tag, joint("ankle", side), joint("ball", side), "shin" + tag)
        add("gun" + tag, joint("wrist", side) + (joint("hand_tip", side) - joint("wrist", side)).normalized() * GRIP_ALONG_HAND, joint("wrist", side) + (joint("hand_tip", side) - joint("wrist", side)).normalized() * GRIP_ALONG_HAND + Vector((0, 1.0, 0)), "hand" + tag)
        add("kneeg" + tag, joint("knee", side), joint("knee", side) + Vector((0, 1.0, 0)), "thigh" + tag)
    bpy.ops.object.mode_set(mode="OBJECT")
    return ob


def bake(ob, name, gait):
    ob.animation_data_create()
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    ob.animation_data.action = act
    rest = {b.name: b.matrix_local.to_3x3() for b in ob.data.bones}
    heads = {b.name: b.head_local.copy() for b in ob.data.bones}
    for pb in ob.pose.bones:
        pb.rotation_mode = "QUATERNION"
    for f in range(gait.N + 1):
        out = gait.pose((f % gait.N) / float(gait.N))
        for pb in ob.pose.bones:
            D, h = out[pb.name]
            par = PARENTS[pb.name]
            Dp = out[par][0] if par else Matrix.Identity(3)
            R = rest[pb.name]
            pb.rotation_quaternion = (R.inverted() @ Dp.inverted() @ D @ R).to_quaternion()
            pb.keyframe_insert("rotation_quaternion", frame=f + 1)
            if pb.name == "root":
                pb.location = R.inverted() @ (h - heads["root"])
                pb.keyframe_insert("location", frame=f + 1)
    return act


# ---- the preview: the real parts moved by their bones
PART_BONE = {"hips": "root", "spine": "spine", "chest": "chest", "head": "head"}
for part, bone in (("kneeg", "kneeg"), ("paul", "upper_arm"), ("clav", "clavicle"), ("arm", "upper_arm"), ("fore", "forearm"), ("hand", "hand"), ("thigh", "thigh"), ("shin", "shin"), ("foot", "foot"), ("gird", "gird")):
    PART_BONE[part + "r"] = bone + ".R"
    PART_BONE[part + "l"] = bone + ".L"


def preview(folder, gif):
    rest_heads = {}
    ob = bpy.data.objects["kagerou_anim"]
    for b in ob.data.bones:
        rest_heads[b.name] = b.head_local.copy()
    ob.hide_render = True
    bpy.ops.import_scene.gltf(filepath=os.path.join(OUT, "kagerou_frame.glb"))
    bpy.ops.import_scene.gltf(filepath=os.path.join(OUT, "kagerou_casing.glb"))
    bpy.context.view_layer.update()
    parts = [(o, o.matrix_world.copy(), PART_BONE.get(o.name.split("_")[0], "chest")) for o in bpy.data.objects if o.type == "MESH"]
    s = bpy.context.scene
    s.render.engine = "BLENDER_WORKBENCH"
    sh = s.display.shading
    sh.light, sh.color_type, sh.show_cavity, sh.show_shadows = "STUDIO", "MATERIAL", True, False
    sh.cavity_type = "BOTH"
    s.render.resolution_x, s.render.resolution_y = 520, 620
    s.world = bpy.data.worlds.new("w")
    s.world.color = (0.72, 0.73, 0.76)
    mg = bpy.data.materials.new("g")
    mg.diffuse_color = (0.25, 0.26, 0.28, 1.0)
    stripes = []
    for i in range(10):
        me = bpy.data.meshes.new("s")
        me.from_pydata([(-14, -1, -0.04), (14, -1, -0.04), (14, 1, -0.04), (-14, 1, -0.04)], [], [(0, 1, 2, 3)])
        me.materials.append(mg)
        st = bpy.data.objects.new("s", me)
        s.collection.objects.link(st)
        stripes.append(st)
    cd = bpy.data.cameras.new("c")
    cd.type = "ORTHO"
    cd.ortho_scale = 24.0
    cd.sensor_fit = "VERTICAL"
    cd.clip_end = 400
    cam = bpy.data.objects.new("c", cd)
    s.collection.objects.link(cam)
    s.camera = cam
    C = Vector((0, 1.0, 9.5))
    os.makedirs(folder, exist_ok=True)
    guns = []
    for tag in (".R", ".L"):
        bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, "assets", "tsf", "v3", "v3_type87.glb"))
        bpy.context.view_layer.update()
        o = bpy.context.selected_objects[0]
        for m_ in o.data.materials:
            m_.diffuse_color = (0.14, 0.15, 0.17, 1.0)  # (the workbench render ignores its painted map)
        guns.append((o, Matrix.Translation(rest_heads["gun" + tag]) @ Matrix.Scale(RIFLE_SCALE, 4), "gun" + tag))
    only = sys.argv[sys.argv.index("--only") + 1].split(",") if "--only" in sys.argv else None
    for name, g in GAITS.items():
        if only and name not in only:
            continue
        gait = Gait(g)
        for o, _, _ in guns:
            o.hide_render = not g.get("gun")
        frames = range(gait.N) if gif else [int(round(gait.N * i / 10.0)) % gait.N for i in range(10)]
        for f in frames:
            out = gait.pose(f / float(gait.N))
            for o, M, bone in parts + guns:
                D, h = out[bone]
                r = rest_heads[bone]
                o.matrix_world = Matrix.Translation(h) @ D.to_4x4() @ Matrix.Translation(-r) @ M
            t = f / float(gait.N) * gait.T
            for i, st in enumerate(stripes):
                st.location = (0, ((i * 8.0 - g["speed"] * t) % 80.0) - 40.0, 0)
            bpy.context.view_layer.update()
            for v, off in (("s", (60, 0, 0)), ("q", (42, 42, 12)), ("f", (0, 60, 0))) if gif else (("s", (60, 0, 0)), ("q", (42, 42, 12))):
                cam.location = C + Vector(off)
                cam.rotation_euler = (C - cam.location).to_track_quat("-Z", "Y").to_euler()
                s.render.filepath = os.path.join(folder, "%s_%s_%03d.png" % (name, v, f))
                bpy.ops.render.render(write_still=True)


args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ob = build_armature()
meta = {}
for name, g in GAITS.items():
    gait = Gait(g)
    bake(ob, name, gait)
    print("GAIT", name, "frames", gait.N, "cycle", round(gait.T, 3), "speed", g["speed"], "stride", round(g["speed"] * gait.T, 2), "over-stretched samples", gait.stretched, "lowest sole point", round(gait.low, 3))
    meta[name] = {"frames": gait.N, "cycle": gait.T, "speed": g["speed"], "stride": g["speed"] * gait.T, "duty": g["duty"]}
if "--preview" in args:
    preview(args[args.index("--preview") + 1], "--gif" in args)
else:
    ob.animation_data.action = None
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "src", "kagerou_anim.blend"))
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "kagerou_anim.glb"), export_format="GLB", use_selection=True, export_animations=True, export_animation_mode="ACTIONS", export_force_sampling=True, export_frame_step=1, export_rest_position_armature=False)
    json.dump({"fps": FPS, "gaits": meta}, open(os.path.join(OUT, "kagerou_anim.json"), "w"), indent=1)
    print("ANIM saved")
