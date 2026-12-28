#!/usr/bin/env python3
"""The native pose's shared layout (docs/native_pose_plan.md, 2026-12-15).

PoseCore.legs (native/swarm/src/pose_core.cpp) is the gait and leg part of MechModel._pose in C++: numbers in, numbers out.
This writes both ends of that hand-over from one list, so they can't fall out of step:

    native/swarm/src/pose_core_io.h   the C++ indices (I_*, O_*, C_*)
    scripts/pose_native_io.gd         PoseNativeIO: pack (the model -> in), unpack (out -> the model), expect (the GDScript
                                      pose's own results, laid out as the C++ returns them: --pose-parity), consts

Run after changing a list here:  python tools/gen_pose_native.py   then tools/build_native.sh
"""
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# --- the tuning constants (read from MechModel once: one copy of the numbers) ---
CONSTS = []


def c(name, expr=None, n=1):
    expr = expr or "MechModel." + name
    if n == 1:
        CONSTS.append((name, "float(%s)" % expr))
    else:
        for k, ax in enumerate("xyzw"[:n]):
            CONSTS.append(("%s_%s" % (name, ax.upper()), "%s.%s" % (expr, ax)))


for nm in ["HARD_LAND_T", "PG_BETA", "PG_RUN_BETA", "PG_SWAY", "PG_ROLL", "DRAG_LEAN", "SLIDE_LEAN", "HARD_LAND_LEAN", "SKIM_LEAN"]:
    c(nm)
c("PG_LEAN", n=2)
for nm in ["K89_LEAN", "K89_RUN_LEAN", "PG_TILT", "HOP_LEAN", "PG_PELVIS_MAX"]:
    c(nm)
c("PG_HIP_FWD", n=2)
for nm in ["ONEHAND_TWIST", "SHIELD_BLOCK_TWIST", "PG_TORSO"]:
    c(nm)
c("PG_NOD", n=2)
for nm in ["PG_TWIST", "PG_RUN_TWIST", "ONEHAND_STEP"]:
    c(nm)
c("DRAG_POSE", n=4)
c("CROUCH", n=4)
for nm in ["GROUND_SOLE", "LOW_SOLE"]:
    c(nm)
c("SKATE_LEAD", n=3)
c("SKATE_BACK", n=3)
c("SKIM_STIFF", n=4)
c("SKIM_LEAD", n=2)
c("SKIM_BOB", n=2)
c("VDASH_UP", n=4)
c("VDASH_DOWN", n=4)
c("VDASH_UP_WT", "MechModel.VDASH_UP_W")  # (the weights: _W is the Vector4s' fourth)
c("VDASH_DOWN_WT", "MechModel.VDASH_DOWN_W")
for nm in ["FOOT_EASE", "PEND_AY_DEAD"]:
    c(nm)
c("JUMP_LOW", n=2)
c("JUMP_GROUND", n=2)
c("JUMP_LOW_TRAIL")
c("BRACE_STAGGER", n=4)
c("JUMP_BRACE", n=2)
c("GROUND_BRACE", n=2)
for nm in ["CLIMB_THIGH", "CLIMB_KNEE"]:
    c(nm)
c("SKIM_JIG", n=2)
c("SKATE_GIVE", n=3)
c("PG_REACH", n=2)
c("PG_RUN_REACH", n=2)
for nm in ["LAT_REACH", "PG_STRIKE_SPAN"]:
    c(nm)
c("PG_RUN_SPAN", n=2)
for nm in ["PG_VAULT", "PG_RUN_VAULT"]:
    c(nm)
c("PG_BOB", n=2)
for nm in ["PG_LOAD", "PG_RUN_LOAD", "PG_RUN_FLOAT"]:
    c(nm)
c("PG_TOE_OFF", n=2)
for nm in ["PG_WALK_LIFT", "PG_RUN_LIFT", "PG_OVERREACH", "RUN_KEYED", "PG_RUN_STRIKE", "PG_STRIKE", "PG_SWING_TOE", "LAT_OUT", "PG_SWING_KNEE",
           "PG_RUN_SWING_KNEE", "ANK_SWING_POINT"]:
    c(nm)
c("ANK_RANGE", n=2)
for nm in ["ANK_WORLD_MAX", "ANK_TOE_CLEAR", "PLANT_MIN_CYCLE"]:
    c(nm)
c("PG_SWEEP", n=2)
c("PG_THIGH", n=2)
c("RA_LEG")
c("TURN_STEP_M", "PilotMech.TURN_STEP_M")
c("DYN_KNEE_MAX", "DynPose.KNEE_MAX_BEND")

# --- in: (name, GDScript expression). m: the model; delta, se: _pose's; p: the mixed key pose (_pb); r: the model's rig
# numbers (PoseNative.rig_of); t: this pose's table ids; d: the dynamic poses' springs; agl: metres above the ground (only read in the air) ---
IN = [
    ("SE", "se"), ("DELTA", "delta"), ("AIR", "m._air"), ("T_LAND", "m._t_land"), ("LAND_AMT", "m._land_amt"), ("HARD_K", "m._hard_k"),
    ("FALLEN", "float(m.fallen)"), ("CROUCH_S", "m._crouch_s"), ("AMP", "m._amp"), ("PLANTED", "float(m.planted_gait)"), ("RUN", "m._run"),
    ("BOUND", "m._bound"), ("STRIDE", "m.stride"), ("PH_OFF", "m._ph_off"), ("GAIT_PH", "m._gait_ph"),
    ("VLOC_X", "m._vloc.x"), ("VLOC_Y", "m._vloc.y"), ("VLOC_Z", "m._vloc.z"),
    ("GDIR_X", "m._gdir.x"), ("GDIR_Y", "m._gdir.y"), ("GDIR_LEG_X", "m._gdir_leg.x"), ("GDIR_LEG_Y", "m._gdir_leg.y"),
    ("GBACK", "float(m._gback)"), ("SKIM", "m._skim"), ("SLIDE", "m._slide"), ("RUN_MODE", "float(m.run_mode)"), ("YAW_RATE", "m._yaw_rate"),
    ("GROUNDED", "float(m.grounded)"),
    ("HAS_TABLES", "t[0]"), ("HAS_TURN", "t[1]"), ("ID_RA", "t[2]"), ("ID_SIDE", "t[3]"), ("ID_BACK", "t[4]"), ("ID_TURN", "t[5]"),
    ("RA_PH", "m._ra_ph"), ("DRAG_SIDE", "m._drag_side()"),
    ("SWAY_X", "m.sway.x"), ("BOB_X", "m.bob.x"), ("SWING_X", "m.swing.x"), ("BANK_X", "m.bank.x"),
    ("SP_WEIGHT", "m._sp_weight"), ("SP_TORSO", "m._sp_torso"), ("SP_HEAD", "m._sp_head"),
    ("SP_TOE0", "m._sp_toe[0]"), ("SP_TOE1", "m._sp_toe[1]"), ("ST_THIGH0", "m._st_thigh[0]"), ("ST_THIGH1", "m._st_thigh[1]"),
    ("ST_KNEE0", "m._st_knee[0]"), ("ST_KNEE1", "m._st_knee[1]"), ("ST_LAT0", "m._st_lat[0]"), ("ST_LAT1", "m._st_lat[1]"),
    ("STAND_DX", "r[17]"), ("STAND_DY", "r[18]"), ("SPLAY", "r[19]"),
    ("ONEHAND0", "m.onehand[0]"), ("ONEHAND1", "m.onehand[1]"), ("AIM_Y", "m._aim_y.x"), ("AIM_P", "m._aim_p.x"), ("ARMS_K", "m._arms_k"),
    ("SHIELD_FITTED", "float(m.shield_fitted)"), ("SBLOCK_W", "m._sblock_w"), ("SHIELD_SIDE", "float(m.shield_side)"), ("SBROKEN_W", "m._sbroken_w"),
    ("P_HIP", "p[0]"), ("P_TORSO", "p[1]"),
    ("P_LEG0", "p[10]"), ("P_LEGLAT0", "p[11]"), ("P_SHIN0", "p[12]"), ("P_FOOT0", "p[13]"),
    ("P_LEG1", "p[14]"), ("P_LEGLAT1", "p[15]"), ("P_SHIN1", "p[16]"), ("P_FOOT1", "p[17]"),
    ("LEG_YAW", "m._leg_yaw"), ("T_AIR", "m._t_air"), ("JET", "m._jet"),
    ("THIGH_L", "r[14]"), ("SHIN_L", "r[15]"), ("ANKLE", "r[16]"),
    ("HEEL", "r[0]"), ("TOE", "r[1]"), ("HAS_BALL", "r[2]"), ("BALL_X", "r[3]"), ("BALL_Y", "r[4]"), ("LEG_X", "r[5]"),
    ("GAIT_STIFF", "r[6]"), ("GAIT_LIFT", "r[7]"), ("GAIT_KNEE", "r[8]"), ("CROUCH_SPLAY", "r[9]"), ("GAIT_CALM", "r[10]"),
    ("WALK_STILL", "r[11]"), ("K89", "r[12]"), ("SLIP_MUL", "r[13]"),
    ("ACC_X", "m._acc.x"), ("ACC_Y", "m._acc.y"), ("ACC_Z", "m._acc.z"), ("AGL", "agl"),
    ("CLIMB_K", "m._climb_k"), ("HOVER_T", "m._hover_t"), ("VDASH_S", "m._vdash_s"),
    ("BROKEN", "float(m.broken)"), ("LEG_DEAD0", "float(m._leg_dead(0))"), ("LEG_DEAD1", "float(m._leg_dead(1))"),
]
# (the dynamic poses, DynPose: d[0] on, d[1..] its springs' values, DynPose.C_* in order)
IN.append(("DYN", "d[0]"))
for _k in range(21):
    IN.append(("DP%d" % _k, "d[%d]" % (_k + 1)))

# --- both ways: state the C++ reads and hands back changed (name, GDScript lvalue, kind) ---
STATE = [
    ("JUMP_LOW", "m._jump_low", "f"), ("JUMP_GROUND", "m._jump_ground", "f"),
    ("STEP_LEN", "m.step_len", "f"), ("HIPS_Z", "m.hips.position.z", "f"),
    ("LAST_GP0", "m._last_gp[0]", "f"), ("LAST_GP1", "m._last_gp[1]", "f"), ("FW_S0", "m._fw_s[0]", "f"), ("FW_S1", "m._fw_s[1]", "f"),
    ("PG_LIFT0", "m._pg_lift[0]", "f"), ("PG_LIFT1", "m._pg_lift[1]", "f"), ("PG_SWING0", "m._pg_swing[0]", "b"), ("PG_SWING1", "m._pg_swing[1]", "b"),
]
for arr in ["_pend_thigh", "_pend_knee", "_pend_lat", "_sk_th", "_sk_kn", "_sa_th", "_sa_kn", "_sa_lat"]:
    for i in (0, 1):
        STATE.append(("%s%d" % (arr[1:].upper(), i), "m.%s[%d]" % (arr, i), "v2"))

# --- out only: (name, how the GDScript pose's own value is read (expect), the statement that applies o[k] (unpack; None: _pose reads it)) ---
OUT = []
LOCALS = ["UP", "WG", "WAIR", "WC", "KS", "BETA", "GK_FULL", "GK", "HIP_DEG", "BODY_DEG", "FWD_PITCH", "HMAX", "HMIN", "FOOTFALLS"]
for k, nm in enumerate(LOCALS):
    OUT.append((nm, "loc[%d]" % k, "m.footfalls += int({0})" if nm == "FOOTFALLS" else None))
for nm, lv in [("HARD_ENV", "m._hard_env"), ("STANCE_K", "m._stance_k"), ("PH", "m._ph"), ("GAIT_PH_O", "m._gait_ph"), ("RA_PH_O", "m._ra_ph"),
               ("RA_W", "m._ra_w"), ("HIP_LAST", "m._hip_last"), ("HIPS_X", "m.hips.position.x")]:
    OUT.append((nm, lv, lv + " = {0}"))
for k in range(8):
    OUT.append(("LPOSE%d" % k, "m._lpose[%d]" % k, "m._lpose[%d] = {0}" % k))
for i in (0, 1):
    OUT.append(("REACH%d" % i, "m._reach[%d]" % i, "m._reach[%d] = {0}" % i))
    OUT.append(("RA_LH%d" % i, "m._ra_lh[%d]" % i, "m._ra_lh[%d] = {0}" % i))


def vec(name, node, comps="xyz"):
    """A node's rotation: one statement for the three (or the named) components."""
    OUT.append((name + "_" + comps[0].upper(), "%s.rotation.%s" % (node, comps[0]), "@rot:%s:%s" % (node, comps)))
    for ax in comps[1:]:
        OUT.append((name + "_" + ax.upper(), "%s.rotation.%s" % (node, ax), ""))


for k, col in enumerate("xyz"):
    for j, ax in enumerate("xyz"):
        OUT.append(("HB_%s%s" % (col.upper(), ax.upper()), "m.hips.basis.%s.%s" % (col, ax), "@basis" if k == 0 and j == 0 else ""))
vec("TORSO", "m.torso")
vec("HEAD", "m.head", "xy")
for i in (0, 1):
    vec("LEG%d" % i, "m.legs[%d]" % i)
    vec("SHIN%d" % i, "m.shins[%d]" % i, "x")
    vec("FOOT%d" % i, "m.feet[%d]" % i, "xz")
OUT.append(("RA_SET", "NAN", ""))
RA_COLS = 13
for k in range(RA_COLS):
    OUT.append(("RA_ROW%d" % k, "(m._ra_row[%d] if m._ra_w > 0.0 and m._ra_row.size() > %d else NAN)" % (k, k), ""))


def main():
    in_all = IN + [("S_" + n, lv, kind) for n, lv, kind in STATE]
    # the flat lists
    in_names = []
    pack = []
    for e in IN:
        pack.append("\ta[%d] = %s" % (len(in_names), e[1]))
        in_names.append("I_" + e[0])
    st_in0 = len(in_names)
    for n, lv, kind in STATE:
        if kind == "v2":
            pack.append("\ta[%d] = %s.x" % (len(in_names), lv))
            in_names.append("I_S_%s_X" % n)
            pack.append("\ta[%d] = %s.y" % (len(in_names), lv))
            in_names.append("I_S_%s_Y" % n)
        else:
            pack.append("\ta[%d] = %s" % (len(in_names), ("float(%s)" % lv) if kind == "b" else lv))
            in_names.append("I_S_" + n)
    out_names = []
    unpack = []
    expect = []
    gdc = []
    for n, lv, kind in STATE:
        k = len(out_names)
        if kind == "v2":
            unpack.append("\t%s = Vector2(o[%d], o[%d])" % (lv, k, k + 1))
            expect.append("\te[%d] = %s.x" % (k, lv))
            expect.append("\te[%d] = %s.y" % (k + 1, lv))
            out_names += ["O_S_%s_X" % n, "O_S_%s_Y" % n]
        elif kind == "b":
            unpack.append("\t%s = o[%d] > 0.5" % (lv, k))
            expect.append("\te[%d] = float(%s)" % (k, lv))
            out_names.append("O_S_" + n)
        else:
            unpack.append("\t%s = o[%d]" % (lv, k))
            expect.append("\te[%d] = %s" % (k, lv))
            out_names.append("O_S_" + n)
    n_state_lines = len(unpack)
    for n, rd, ap in OUT:
        k = len(out_names)
        out_names.append("O_" + n)
        expect.append("\te[%d] = %s" % (k, rd))
        if ap is None:
            gdc.append("const O_%s := %d" % (n, k))
        elif ap == "@basis":
            unpack.append("\tm.hips.basis = Basis(Vector3(o[%d], o[%d], o[%d]), Vector3(o[%d], o[%d], o[%d]), Vector3(o[%d], o[%d], o[%d]))" % tuple(range(k, k + 9)))
        elif ap.startswith("@rot:"):
            _, node, comps = ap.split(":")
            v = {"x": "0.0", "y": "0.0", "z": "0.0"}
            for j, ax in enumerate(comps):
                v[ax] = "o[%d]" % (k + j)
            unpack.append("\t%s.rotation = Vector3(%s, %s, %s)" % (node, v["x"], v["y"], v["z"]))
        elif ap:
            unpack.append("\t" + ap.format("o[%d]" % k))
    k_set = out_names.index("O_RA_SET")
    unpack.append("\tif o[%d] > 0.5:" % k_set)
    unpack.append("\t\tif m._ra_row.size() != %d:" % RA_COLS)
    unpack.append("\t\t\tm._ra_row = PackedFloat32Array()")
    unpack.append("\t\t\tm._ra_row.resize(%d)" % RA_COLS)
    for j in range(RA_COLS):
        unpack.append("\t\tm._ra_row[%d] = o[%d]" % (j, k_set + 1 + j))

    h = ["// GENERATED by tools/gen_pose_native.py: do not edit. PoseCore's in / out / constant indices.", "#pragma once", "", "enum PoseIn {"]
    h += ["\t%s = %d," % (n, k) for k, n in enumerate(in_names)]
    h += ["\tI_COUNT = %d" % len(in_names), "};", "", "enum PoseOut {"]
    h += ["\t%s = %d," % (n, k) for k, n in enumerate(out_names)]
    h += ["\tO_COUNT = %d" % len(out_names), "};", "", "enum PoseConst {"]
    h += ["\tC_%s = %d," % (n, k) for k, (n, _) in enumerate(CONSTS)]
    h += ["\tC_COUNT = %d" % len(CONSTS), "};", "", "#define POSE_RA_COLS %d" % RA_COLS, ""]
    # --- PoseBody: what crosses each pose (small), what is set once (the rig), what it reads from the arrays handed to it, what it keeps ---
    small, maps = [], {"r": [], "p": [], "t": [], "d": []}
    for k, (n, e) in enumerate(IN):
        if n in ("GAIT_PH", "RA_PH"):
            continue  # (kept: fed back from the last pose's results)
        mt = re.match(r"^([rptd])\[(\d+)\]$", e)
        if mt:
            maps[mt.group(1)].append((k, int(mt.group(2))))
        else:
            small.append((k, e))
    fb = [(st_in0 + j, j) for j in range(len(in_names) - st_in0)]
    fb += [(in_names.index("I_GAIT_PH"), out_names.index("O_GAIT_PH_O")), (in_names.index("I_RA_PH"), out_names.index("O_RA_PH_O"))]
    so = ["O_" + n for n in LOCALS] + ["O_HARD_ENV", "O_STANCE_K", "O_PH", "O_RA_PH_O", "O_RA_W", "O_S_STEP_LEN", "O_REACH0", "O_REACH1", "O_RA_LH0", "O_RA_LH1",
                                       "O_RA_ROW3", "O_RA_ROW9"]
    # (the joints: written by the script. Ten setter calls from the extension cost ~23 us more than the script's own, 2026-12-15)
    jb = len(so)
    so += ["O_HB_%s%s" % (c_, a_) for c_ in "XYZ" for a_ in "XYZ"] + ["O_HIPS_X", "O_S_HIPS_Z", "O_TORSO_X", "O_TORSO_Y", "O_TORSO_Z", "O_HEAD_X", "O_HEAD_Y"]
    for i_ in (0, 1):
        so += ["O_LEG%d_X" % i_, "O_LEG%d_Y" % i_, "O_LEG%d_Z" % i_, "O_SHIN%d_X" % i_, "O_FOOT%d_X" % i_, "O_FOOT%d_Z" % i_]
    h += ["static const int POSE_SMALL_IN[] = { %s };" % ", ".join(str(k) for k, _ in small), "#define POSE_N_SMALL %d" % len(small)]
    for key, nm in (("r", "RIG"), ("p", "P"), ("t", "T"), ("d", "D")):
        h += ["static const int POSE_%s_MAP[][2] = { %s };" % (nm, ", ".join("{ %d, %d }" % kv for kv in maps[key])), "#define POSE_N_%s %d" % (nm, len(maps[key]))]
    h += ["static const int POSE_FB[][2] = { %s };" % ", ".join("{ %d, %d }" % kv for kv in fb), "#define POSE_N_FB %d" % len(fb)]
    h += ["static const int POSE_SMALL_OUT[] = { %s };" % ", ".join(so), "#define POSE_N_SMALL_OUT %d" % len(so), ""]
    with open(os.path.join(ROOT, "native", "swarm", "src", "pose_core_io.h"), "w", newline="\n") as f:
        f.write("\n".join(h))

    g = ["class_name PoseNativeIO", "## GENERATED by tools/gen_pose_native.py: do not edit. The native pose's hand-over (PoseCore.legs): the model's numbers",
         "## packed for the C++, its results put back, and (--pose-parity) the GDScript pose's own results in the same layout.", "",
         "const N_IN := %d" % len(in_names), "const N_OUT := %d" % len(out_names), "const N_CONST := %d" % len(CONSTS), "const N_LOC := %d" % len(LOCALS), ""]
    g += gdc
    g += ["const OUT_NAMES := [" + ", ".join('"%s"' % n[2:] for n in out_names) + "]", "", "",
          "static func consts() -> PackedFloat64Array:", "\treturn PackedFloat64Array(["]
    g += ["\t\t%s," % e for _, e in CONSTS]
    g += ["\t])", "", "",
          "static func pack(m: MechModel, a: PackedFloat64Array, delta: float, se: float, p: PackedFloat32Array, r: PackedFloat64Array, t: PackedFloat64Array, d: PackedFloat64Array, agl: float) -> void:"]
    g += pack
    g += ["", "", "static func unpack(m: MechModel, o: PackedFloat64Array) -> void:"]
    g += unpack
    g += ["", "", "static func expect(m: MechModel, loc: PackedFloat64Array) -> PackedFloat64Array:", "\tvar e := PackedFloat64Array()", "\te.resize(N_OUT)"]
    g += expect
    g += ["\treturn e", "", "",
          "## (PoseBody) the numbers that cross every pose: the rest it keeps, or reads from the arrays handed to it.",
          "static func pack_small(m: MechModel, a: PackedFloat64Array, delta: float, se: float, agl: float) -> void:"]
    g += ["\ta[%d] = %s" % (j, e) for j, (_, e) in enumerate(small)]
    q = len(LOCALS)
    g += ["", "", "## (PoseBody) its results the rest of the pose and the game read (the joints it wrote itself; the leg state it keeps).",
          "static func unpack_small(m: MechModel, o: PackedFloat64Array) -> void:",
          "\tm.footfalls += int(o[%d])" % (q - 1), "\tm._hard_env = o[%d]" % q, "\tm._stance_k = o[%d]" % (q + 1), "\tm._ph = o[%d]" % (q + 2),
          "\tm._ra_ph = o[%d]" % (q + 3), "\tm._ra_w = o[%d]" % (q + 4), "\tm.step_len = o[%d]" % (q + 5), "\tm._reach[0] = o[%d]" % (q + 6),
          "\tm._reach[1] = o[%d]" % (q + 7), "\tm._ra_lh[0] = o[%d]" % (q + 8), "\tm._ra_lh[1] = o[%d]" % (q + 9),
          "\tif o[%d] > 0.0:" % (q + 4), "\t\tif m._ra_row.size() != %d:" % RA_COLS, "\t\t\tm._ra_row = PackedFloat32Array()", "\t\t\tm._ra_row.resize(%d)" % RA_COLS,
          "\t\tm._ra_row[3] = o[%d]" % (q + 10), "\t\tm._ra_row[9] = o[%d]" % (q + 11),
          "\tm.hips.transform = Transform3D(Basis(Vector3(o[%d], o[%d], o[%d]), Vector3(o[%d], o[%d], o[%d]), Vector3(o[%d], o[%d], o[%d])), Vector3(o[%d], m.hips.position.y, o[%d]))" % tuple(range(jb, jb + 11)),
          "\tm.torso.rotation = Vector3(o[%d], o[%d], o[%d])" % (jb + 11, jb + 12, jb + 13), "\tm.head.rotation = Vector3(o[%d], o[%d], 0.0)" % (jb + 14, jb + 15),
          "\tm.legs[0].rotation = Vector3(o[%d], o[%d], o[%d])" % (jb + 16, jb + 17, jb + 18), "\tm.shins[0].rotation = Vector3(o[%d], 0.0, 0.0)" % (jb + 19), "\tm.feet[0].rotation = Vector3(o[%d], 0.0, o[%d])" % (jb + 20, jb + 21),
          "\tm.legs[1].rotation = Vector3(o[%d], o[%d], o[%d])" % (jb + 22, jb + 23, jb + 24), "\tm.shins[1].rotation = Vector3(o[%d], 0.0, 0.0)" % (jb + 25), "\tm.feet[1].rotation = Vector3(o[%d], 0.0, o[%d])" % (jb + 26, jb + 27),
          "", "", "## (PoseBody) the leg state it kept, back into the model (o: its last full results): before the script's own pose runs again.",
          "static func unpack_state(m: MechModel, o: PackedFloat64Array) -> void:"]
    g += unpack[:n_state_lines]
    g += ["\tm._gait_ph = o[%d]" % out_names.index("O_GAIT_PH_O"), "\tm._hip_last = o[%d]" % out_names.index("O_HIP_LAST")]
    g += ["\tm._lpose[%d] = o[%d]" % (j, out_names.index("O_LPOSE0") + j) for j in range(8)]
    g += [""]
    gdc2 = ["const N_SMALL_OUT := %d" % len(so), "const N_SMALL := %d" % len(small), "const N_RIG := %d" % (max(v for _, v in maps["r"]) + 1)] + ["const SO_%s := %d" % (n, j) for j, n in enumerate(LOCALS)]
    g[g.index("const N_LOC := %d" % len(LOCALS)) + 1:g.index("const N_LOC := %d" % len(LOCALS)) + 1] = gdc2
    with open(os.path.join(ROOT, "scripts", "pose_native_io.gd"), "w", newline="\n") as f:
        f.write("\n".join(g))
    print("in %d, out %d, consts %d" % (len(in_names), len(out_names), len(CONSTS)))


if __name__ == "__main__":
    main()
