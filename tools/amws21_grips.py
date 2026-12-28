"""The AMWS-21's hands, off the Type 87's (a player 2026-12-16, passed on by the Developer: "When equipping the AMWS-21 Support on
right hand, the arms are all tangled up"; the Developer: "looking messy, needs posing better, arm is all crooked").

data/tsf_hand_grips.json holds what the Developer posed in the Pose Lab, per machine and per gun: the AC Type 87 in each hand, the
Type 87 Support in both. The two AMWS-21s had nothing there, so their hands came from the guns' bare points: the wrist inside the
receiver, bent 35-48 degrees off its forearm, and the Support's right elbow folded up beside the head. Here each AMWS-21 takes the
Type 87's hold of the same kind, moved to where the same things are on this gun (its frame: x right, y up, z back, rifle units):

  gun_l / gun_r: the hand moved by GRIP, from the Type 87's pistol grip and trigger to this one's. No turn: the two grips stand
      nearly alike, and the wrist stays as straight as it was posed.
  support_l: the left hand moved by PALM, from under the Type 87 Support's fore-end to the ribbed panel ahead of the 120 mm's
      magazine (tools/blender/amws21_traced.py --variant=support).
  its stance: the Type 87 Support's, the pistol grip where its is on the chest at every aim: the gun swings about the same point off
      its grip ("mid": the Type 87 Support's middle moved by GRIP; about its own middle, further forward, the right wrist folded
      over in NOE and aiming up), drawn back by PULL (its left grip is further out); the elbows' ways as posed.

An entry posed on the gun itself in the Pose Lab (its "from" isn't this tool's) is kept.
Run: python tools/amws21_grips.py
"""
import copy
import json
import math
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GRIPS = os.path.join(ROOT, "data", "tsf_hand_grips.json")
MARK = "the Type 87's, re-fitted (tools/amws21_grips.py)"
GRIP = (0.0, 0.36, -0.35)
RAKE = 0.49 - 0.24  # (the two guns' "rake", data/equipment/guns: TsfHands.grip_xf turns the hand by it on top of the grip here: taken off)
PALM = (0.0, 0.13, -1.1)
PULL = {"f4": 0.2, "f15": 0.2, "t94": 0.1}  # m
TWIST = {"f4": -0.7, "f15": -0.45, "t94": -0.45}  # the chest's turn (the rig's "two_twist", MechModel.TWO_HAND_TWIST)
MID_T87S = (0.0, 0.965, -0.98)  # its mesh's middle (its box's: what TsfHands.support_stance "gun" places)


def made(e):
    return e is None or str(e.get("from", "")).startswith(MARK)


def moved_gun(e, d):
    """gun_xf: the gun in the hand's frame (basis columns, then origin). The hand d further along the gun: the gun that much back in
    the hand; then the whole of it turned back by RAKE, so the hand lies on the gun as it did on the Type 87."""
    e = copy.deepcopy(e)
    a = e["gun_xf"]
    a = a[:9] + [a[9 + r] - sum(a[c * 3 + r] * d[c] for c in range(3)) for r in range(3)]
    c, s = math.cos(-RAKE), math.sin(-RAKE)
    e["gun_xf"] = [v for i in range(0, 12, 3) for v in (a[i], c * a[i + 1] - s * a[i + 2], s * a[i + 1] + c * a[i + 2])]
    e["from"] = MARK
    return e


def moved_support(e, style):
    e = copy.deepcopy(e)
    a = e["hand_in_gun"]
    e["hand_in_gun"] = a[:9] + [a[9 + r] + PALM[r] for r in range(3)]
    o = [math.sin(-TWIST[style]) * PULL[style], 0.0, math.cos(-TWIST[style]) * PULL[style]]  # (back along the gun, in the turned chest)
    st = e["stance"]
    st["gun"] = [round(st["gun"][r] + o[r], 3) for r in range(3)]
    st["mid"] = [round(MID_T87S[r] + GRIP[r], 3) for r in range(3)]
    st["from"] = MARK
    e["from"] = MARK
    return e


def main():
    raw = open(GRIPS, encoding="utf8", newline="").read()
    data = json.loads(raw)
    for style, g in data.items():
        if not isinstance(g, dict) or "type87v3" not in g or "t87s" not in g:
            continue
        new = {"amws21": {k: moved_gun(g["type87v3"][k], GRIP) for k in ("gun_l", "gun_r")},
               "amws21s": {"gun_r": moved_gun(g["t87s"]["gun_r"], GRIP), "support_l": moved_support(g["t87s"]["support_l"], style)}}
        for gun, es in new.items():
            old = g.setdefault(gun, {})
            for k, e in es.items():
                if made(old.get(k)):
                    old[k] = e
            print(style, gun, sorted(old))
    txt = json.dumps(data, indent=1, ensure_ascii=False)
    nl = "\r\n" if "\r\n" in raw else "\n"
    with open(GRIPS + ".tmp", "w", encoding="utf8", newline="") as f:
        f.write(txt.replace("\n", nl) + (nl if raw.endswith("\n") else ""))
    os.replace(GRIPS + ".tmp", GRIPS)


if __name__ == "__main__":
    main()
