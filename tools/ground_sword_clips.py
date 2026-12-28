"""THE GROUND SWORD STYLE's clips (tools/ground_sword_build.sh, step 3): the raw keys of each source action
(assets/anim/ground/src/raw/<action>.json, tools/blender/mocap_sword_keys.py's) trimmed, joined (a cut, then its recovery) and
marked, into assets/anim/ground/<clip>.json for SwordGround:
  "keys"   as SwordMocap reads them (a joined part's hips' turn and travel carried on from where the last part left them)
  "slow"   how much slower than the human the machine plays it (a 20 m machine: heavier)
  "chain"  (of the clip, 0..1) the cut done: the next cut of the chain may start from here; the rest is its recovery
  "live"   [from, to] (of the clip) the blade cutting
  "legs"   the arms stay in the style's guard; only the legs, the hips and the chest's lean and crouch are the clip's (steps, guard)
  "loop"   the guard's breathing, played round
python tools/ground_sword_clips.py
"""
import json, math, os

RAW = "assets/anim/ground/src/raw"
OUT = "assets/anim/ground"
FPS = 30.0

# (name: parts [(raw action, from s, to s)], slow, the chain point (s into the joined clip; None: the end of the first part),
#  the live span (s; None: found from the blade's speed in the first part), flags)
CLIPS = {
    # ONE-HANDED (the sword in one hand, the other free, a rifle or a shield in it): Quaternius' sword library, a cut then its own
    # recovery (each back to the facing it started on). A: the rising draw cut; B: the cut down off the turn; C: the lunging cut;
    # the finisher: the big overhead chop, sunk deep into it.
    "1h_a": ([("Sword_Light_A", 0, None), ("Sword_Light_A_Rec", 0, None)], 1.2, None, None, {}),
    "1h_b": ([("Sword_Regular_A", 0, None), ("Sword_Regular_A_Rec", 0, None)], 1.2, None, None, {}),
    "1h_c": ([("Sword_Heavy_A", 0, None), ("Sword_Heavy_A_Rec", 0, None)], 1.2, None, None, {}),
    "1h_fin": ([("Sword_Attack", 0, None)], 1.15, 0.95, None, {}),
    "1h_thrust": ([("GS_thrust_1h", 0, None)], 1.15, 0.62, (0.22, 0.5), {}),
    # TWO-HANDED (the Gekishin's grip: both hands on the hilt): Mixamo's Great Sword captures. A: the two quick strokes; B: the big
    # rising and falling cut; C: the cross and back of the long combo; the finisher: the full turn round.
    "2h_a": ([("Great_Sword_Slash_3", 0.05, None)], 1.25, 0.78, (0.08, 0.68), {}),
    "2h_b": ([("Great_Sword_Slash_2", 0.18, 1.72)], 1.25, 1.2, (0.25, 1.15), {}),
    "2h_c": ([("Great_Sword_Slash", 0.62, 2.0)], 1.25, 1.12, (0.08, 1.1), {}),
    "2h_fin": ([("Great_Sword_High_Spin_Attack", 0.0, None)], 1.3, 1.3, (0.3, 1.25), {}),
    "2h_thrust": ([("GS_thrust_2h", 0, None)], 1.2, 0.62, (0.22, 0.5), {}),
}
for st in ("1h", "2h", "dual"):
    CLIPS["guard_" + st] = ([("GS_guard_" + st, 0, None)], 1.0, 0.0, (0.0, 0.0), {"legs": True, "loop": True})
    for w in ("l", "r", "b", "f"):
        CLIPS["step_%s_%s" % (w, st)] = ([("GS_step_%s_%s" % (w, st), 0, None)], 1.05, 0.40, (0.0, 0.0), {"legs": True})


def turn(v, deg):
    """[right, forward] in a frame turned deg (+ left) from the base, put into the base's."""
    a = math.radians(deg)
    r = (math.cos(a), math.sin(a))  # (that frame's right in the base: + left turns it toward the base's forward)
    f = (-math.sin(a), math.cos(a))
    return [r[0] * v[0] + f[0] * v[1], r[1] * v[0] + f[1] * v[1]]


def part(name, t0, t1):
    ks = json.load(open(os.path.join(RAW, name + ".json")))["keys"]
    i0 = int(round(t0 * FPS))
    i1 = len(ks) - 1 if t1 is None else min(int(round(t1 * FPS)), len(ks) - 1)
    ks = [dict(k) for k in ks[i0:i1 + 1]]
    # (re-based on the trimmed start: the hips' turn and travel from there)
    hy0 = ks[0]["hy"]
    rt0 = ks[0].get("rt", [0, 0])
    for k in ks:
        k["hy"] = round(k["hy"] - hy0, 2)
        if "rt" in k:
            d = [k["rt"][0] - rt0[0], k["rt"][1] - rt0[1]]
            k["rt"] = [round(x, 4) for x in turn(d, -hy0)]
    return ks


def speed(ks):
    """Per key: the blade's turn (deg/s) plus the hand's travel (arm lengths/s, weighted): how hard it's cutting."""
    out = [0.0]
    for i in range(1, len(ks)):
        a, b = ks[i - 1]["d"], ks[i]["d"]
        ang = math.degrees(math.acos(max(-1.0, min(1.0, sum(x * y for x, y in zip(a, b)))))) * FPS
        hv = math.dist(ks[i - 1]["o"], ks[i]["o"]) * FPS * 90.0
        out.append(ang + hv)
    return out


os.makedirs(OUT, exist_ok=True)
for name, (parts, slow, chain_s, live_s, flags) in CLIPS.items():
    keys = []
    first_n = 0
    for pi, (src, t0, t1) in enumerate(parts):
        ks = part(src, t0, t1)
        if keys:  # (carried on from the last part's end: its turn, its travel)
            hy = keys[-1]["hy"]
            rt = keys[-1].get("rt", [0, 0])
            for k in ks:
                k["hy"] = round(k["hy"] + hy, 2)
                if "rt" in k:
                    v = turn(k["rt"], hy)
                    k["rt"] = [round(rt[0] + v[0], 4), round(rt[1] + v[1], 4)]
            ks = ks[1:]
        keys += ks
        if pi == 0:
            first_n = len(keys)
    n = len(keys) - 1
    dur = n / FPS
    chain = (chain_s / dur) if chain_s is not None else (first_n - 1) / n
    if live_s is None:  # (where the cut's first part goes hardest: from the blade's speed, a third of its peak up)
        sp = speed(keys[:first_n])
        pk = max(sp)
        hot = [i for i, v in enumerate(sp) if v >= pk * 0.33]
        live = ((max(hot[0] - 1, 0)) / n, min(hot[-1] + 1, first_n - 1) / n)
    else:
        live = (live_s[0] / dur, live_s[1] / dur)
    c = {"src": "+".join(p[0] for p in parts), "fps": FPS, "slow": slow, "chain": round(min(chain, 1.0), 3),
         "live": [round(live[0], 3), round(live[1], 3)], "keys": keys}
    c.update(flags)
    json.dump(c, open(os.path.join(OUT, name + ".json"), "w"), separators=(",", ":"))
    print("%-14s %5.2f s (x%.2f = %.2f s)  chain %.2f  live %.2f..%.2f  turn %+.0f  travel %s" % (name, dur, slow, dur * slow, c["chain"], live[0], live[1],
          keys[-1]["hy"], keys[-1].get("rt")))
