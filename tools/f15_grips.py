"""The F-15's own copy of the F-4's posed holds (the Developer 2026-12-03: its poses "should mostly carry over from the f4",
"saved as its own variants as they will need slight tweaks probably"). data/tsf_hand_grips.json holds, per model, what the Developer
posed in the Pose Lab on the F-4: each hand's grip on its gun, the two-handed gun's supporting hand and carry, the shield arm carried
and blocking. Those are in the F-4's own measures (its forearm's length, its fist's place in the hand, its fingers' modelled curl and
numbering), so they are not copied as they are: each is re-fitted to the F-15 here and written under "f15", to be tuned from then on
on the F-15 itself (the Pose Lab's saves on it replace these).

  the shield arm (shield_carry_* / shield_block_*): the upper arm's and forearm's turns as posed; the hand and the shield, given in
      the forearm's frame, moved up it by the difference of the two forearms' lengths (the F-15's is shorter).
  the gun grips (gun_l / gun_r / gun2h_r): the gun in the hand's frame, moved by the difference of the two fists' middles (so it sits
      in this hand's fist the same way); each finger segment turned to point as it does on the F-4 (the F-4's turn from its modelled
      curl, taken through both models' modelled segment directions: the same finger by NAME, the numbering differs); no posed finger
      places (the F-15's joints stay its own).
  the supporting hand (support_l): the hand in the gun's frame, moved so its fist's middle is where the F-4's was on the gun.
  the two-handed carries (stance2h, support_l's stance): given in the torso's frame; the gun's place taken from the right shoulder
      and scaled by the two arms' reach, its offset from the centre line scaled the same; the elbow hints keep their directions.

  the fist fit (FIST_FIT, the Developer 2026-12-05: "the hand grip for the machineguns ... should just be able to use the f4 offsets
      though for hand and finger position"): the re-fit above left the F-15's fist 0.35-0.4 m off the F-4's on the gun and turned
      11-15 degrees (its hand's modelled frame and fist differ from what the hands tables' fist centres say). Measured in the game:
      the Pose Lab's --pl-gripdump gives every finger joint in the gun mesh's frame on each machine; the rigid move putting the
      F-15's joints on the F-4's same-named ones (least squares) is laid on each gun grip (gun_l, gun_r, gun2h_r: the gun in the
      hand's frame times its inverse). Re-measure after changing the F-4's grips:  python tools/f15_grips.py --measure=<f4 dump>,<f15 dump>
      (dumps: pose_lab.tscn -- --pl-closeups=<dir>,1 --pl-game --pl-mech=<f4|f15> --pl-hands=gun,gun --pl-gripdump=<out.json>,
      made with FIST_FIT emptied).
  The F-15's own Pose Lab saves (an entry whose "from" isn't the F-4's) are kept.

The Type-94 Shiranui's are made the same way (the Developer 2026-12-12: "copy the hand offsets for first and third person from F4"),
with its own arm and its own fist fit: "t94" below.

Run: python tools/f15_grips.py [t94]      (rewrites that model's entry, "f15" left out, of data/tsf_hand_grips.json from "f4")
"""
import copy
import json
import os
import sys

import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GRIPS = os.path.join(ROOT, "data", "tsf_hand_grips.json")
SRC, DST = "f4", next((a for a in sys.argv[1:] if not a.startswith("-")), "f15")
# MechModel.RIG_F4 / RIG_F15 / RIG_T94: the shoulder (torso frame, the right's), the upper arm's and forearm's lengths
FIST_FITS = {"f15": {
    "l": {"R": [[0.981462, 0.031254, 0.189092], [-0.020811, 0.998159, -0.056963], [-0.190525, 0.051972, 0.980306]], "t": [-0.457874, 0.077943, 0.315862]},
    "r": {"R": [[0.969666, -0.010159, -0.244223], [-0.009834, 0.996706, -0.080506], [0.244236, 0.080465, 0.966372]], "t": [0.504658, 0.236348, 0.300802]},
}, "t94": {
    "l": {"R": [[0.968647, 0.043717, 0.244566], [-0.032857, 0.998292, -0.048315], [-0.24626, 0.038765, 0.968428]], "t": [-0.385361, 0.118671, -0.148767]},
    "r": {"R": [[0.956443, -0.000113, -0.291919], [-0.019355, 0.997775, -0.063801], [0.291277, 0.066672, 0.954313]], "t": [0.431055, 0.284367, -0.152484]},
}}
FIST_FIT = FIST_FITS[DST]
ARM = {"f4": ((3.715, 3.703, 0.919), 2.245, 3.694), "f15": ((2.988, 3.318, 0.231), 2.538, 3.269),
       "t94": ((3.032, 4.07, 0.247), 2.619, 3.515)}


def hands(model):
    return json.load(open(os.path.join(ROOT, "assets", "tsf", model, model + "_hands.json"), encoding="utf8"))["sides"]


def q2m(q):
    x, y, z, w = q
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                     [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def m2q(m):
    t = np.trace(m)
    if t > 0:
        s = np.sqrt(t + 1.0) * 2
        q = [(m[2, 1] - m[1, 2]) / s, (m[0, 2] - m[2, 0]) / s, (m[1, 0] - m[0, 1]) / s, 0.25 * s]
    else:
        i = int(np.argmax(np.diag(m)))
        j, k = (i + 1) % 3, (i + 2) % 3
        s = np.sqrt(1.0 + m[i, i] - m[j, j] - m[k, k]) * 2
        q = [0.0, 0.0, 0.0, 0.0]
        q[i] = 0.25 * s
        q[j] = (m[j, i] + m[i, j]) / s
        q[k] = (m[k, i] + m[i, k]) / s
        q[3] = (m[k, j] - m[j, k]) / s
    q = np.array(q)
    return [float(v) for v in q / np.linalg.norm(q)]


def seg_frame(seg, hinge):
    """A modelled segment's own axes in the hand's frame: along it, its hinge squared to that, and across."""
    y = np.array(seg["tail"], float) - np.array(seg["head"], float)
    y /= np.linalg.norm(y)
    x = np.array(hinge, float)
    x = x - y * x.dot(y)
    x /= np.linalg.norm(x)
    return np.column_stack([x, y, np.cross(x, y)])


def refit_bones(bones, k, H4, H15):
    out = {}
    for name, f4 in H4[k]["fingers"].items():
        f15 = H15[k]["fingers"][name]
        a4, a15 = np.eye(3), np.eye(3)  # (the segment's whole turn from its modelled place, each model's)
        for s4, s15 in zip(f4["segs"], f15["segs"]):
            if s4["part"] not in bones:
                break
            a4 = a4 @ q2m(bones[s4["part"]]["q"])
            want = a4 @ seg_frame(s4, f4["hinge"])  # (where the F-4's segment points, posed)
            n15 = want @ seg_frame(s15, f15["hinge"]).T
            out[s15["part"]] = {"q": m2q(a15.T @ n15)}
            a15 = n15
    return out


def refit_gun(e, k, H4, H15):
    e = copy.deepcopy(e)
    d = np.array(H15[k]["fist"]["centre"]) - np.array(H4[k]["fist"]["centre"])
    if "gun_xf" in e:
        for i in range(3):
            e["gun_xf"][9 + i] += float(d[i])
    if "hand_in_gun" in e:  # (the hand's frame in the gun's: its fist's middle kept where the F-4's was)
        a = e["hand_in_gun"]
        B = np.array([[a[0], a[3], a[6]], [a[1], a[4], a[7]], [a[2], a[5], a[8]]])
        o = np.array(a[9:12]) - B @ d
        e["hand_in_gun"] = a[:9] + [float(v) for v in o]
    if "bones" in e:
        e["bones"] = refit_bones(e["bones"], k, H4, H15)
    if "gun_xf" in e and k in FIST_FIT:  # (gun_xf = the gun in the hand's frame: times the fit's inverse moves the hand by the fit)
        a = e["gun_xf"]
        G = np.eye(4)
        G[:3, :3] = np.array([[a[0], a[3], a[6]], [a[1], a[4], a[7]], [a[2], a[5], a[8]]])
        G[:3, 3] = a[9:12]
        F = np.eye(4)
        F[:3, :3] = np.array(FIST_FIT[k]["R"])
        F[:3, 3] = FIST_FIT[k]["t"]
        N = G @ np.linalg.inv(F)
        e["gun_xf"] = [float(N[r, c]) for c in range(3) for r in range(3)] + [float(v) for v in N[:3, 3]]
    if "stance" in e:
        e["stance"] = refit_stance(e["stance"])
    e["from"] = "the F-4's %s, re-fitted (tools/f15_grips.py)" % e.get("from", "")
    return e


def refit_stance(s):
    s4, u4, f4 = ARM[SRC]
    s15, u15, f15 = ARM[DST]
    k = (u15 + f15) / (u4 + f4)
    out = {"from": "the F-4's %s, re-fitted (tools/f15_grips.py)" % s.get("from", "")}
    sh = {"r": np.array(s15), "l": np.array(s15) * np.array([-1, 1, 1])}
    for side in "lr":
        if "shoulder_" + side in s:
            out["shoulder_" + side] = [round(float(v), 3) for v in sh[side]]
            out["elbow_" + side] = [round(float(v), 3) for v in sh[side] + (np.array(s["elbow_" + side]) - np.array(s["shoulder_" + side]))]
    for key in ("gun", "node"):
        if key in s:
            p = np.array(s[key], float)
            rel = (p - np.array(s4)) * k
            out[key] = [round(float(p[0] * k), 3), round(float(s15[1] + rel[1]), 3), round(float(s15[2] + rel[2]), 3)]
    return out


def refit_shield(e, k):
    e = copy.deepcopy(e)
    s15 = ARM[DST][0]
    dy = ARM[SRC][2] - ARM[DST][2]  # (the F-15's forearm is shorter: the hand and the shield that much nearer the elbow)
    e["arm"]["pos"] = [round((-1 if k == "l" else 1) * s15[0], 2), s15[1], s15[2]]
    e["fore"]["pos"] = [0.0, -ARM[DST][1], 0.0]
    for part in ("palm", "shield"):
        if part in e:
            e[part]["pos"] = [e[part]["pos"][0], round(e[part]["pos"][1] + dy, 2), e[part]["pos"][2]]
    e["from"] = "the F-4's %s, re-fitted (tools/f15_grips.py)" % e.get("from", "")
    return e


def measure(f4_dump, f15_dump):
    """The rigid move (in the gun mesh's frame) putting the F-15's finger joints on the F-4's, per hand: FIST_FIT's values."""
    g4, g15 = json.load(open(f4_dump)), json.load(open(f15_dump))
    H4, H15 = hands(SRC), hands(DST)
    for k in "lr":
        A, B = [], []
        for fn, f4 in H4[k]["fingers"].items():
            for s4, s15 in zip(f4["segs"], H15[k]["fingers"][fn]["segs"]):
                for w in (0, 1):
                    A.append(g15[k][s15["part"]][w])
                    B.append(g4[k][s4["part"]][w])
        A, B = np.array(A), np.array(B)
        ac, bc = A.mean(0), B.mean(0)
        U, _, Vt = np.linalg.svd((A - ac).T @ (B - bc))
        R = Vt.T @ np.diag([1, 1, np.sign(np.linalg.det(Vt.T @ U.T))]) @ U.T
        t = bc - R @ ac
        fit = (R @ A.T).T + t
        print('    "%s": {"R": %s, "t": %s},  # rms %.3f -> %.3f gun units' % (k, json.dumps([[round(float(x), 6) for x in r] for r in R]),
              json.dumps([round(float(x), 6) for x in t]), np.sqrt(((A - B) ** 2).sum(1).mean()), np.sqrt(((fit - B) ** 2).sum(1).mean())))


def own(e):
    """An entry posed on the F-15 itself (kept), not one made here from the F-4's."""
    return isinstance(e, dict) and "from" in e and not str(e["from"]).startswith("the F-4's")


def main():
    for a in sys.argv[1:]:
        if a.startswith("--measure="):
            measure(*a[10:].split(","))
            return
    raw = open(GRIPS, encoding="utf8", newline="").read()
    data = json.loads(raw)
    H4, H15 = hands(SRC), hands(DST)
    old = data.get(DST, {})
    out = {}
    for key, e in data[SRC].items():
        if key.startswith("shield_"):
            out[key] = old[key] if own(old.get(key)) else refit_shield(e, key[-1])
            continue
        g = {}
        for what, v in e.items():  # (a rifle's entries: gun_l, gun_r, gun2h_r, support_l, stance2h)
            if own(old.get(key, {}).get(what)):
                g[what] = old[key][what]
                continue
            g[what] = refit_stance(v) if what == "stance2h" else refit_gun(v, what[-1], H4, H15)
        out[key] = g
    data[DST] = out
    txt = json.dumps(data, indent=1, ensure_ascii=False)
    if "\r\n" in raw:
        txt = txt.replace("\n", "\r\n")
    with open(GRIPS + ".tmp", "w", encoding="utf8", newline="") as f:
        f.write(txt + ("\r\n" if "\r\n" in raw else "\n"))
    os.replace(GRIPS + ".tmp", GRIPS)
    print(DST, "grips:", {k: sorted(v) for k, v in out.items()})


if __name__ == "__main__":
    main()
