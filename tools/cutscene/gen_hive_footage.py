#!/usr/bin/env python3
"""THE VOLK DATA for the classroom's wall screen (the Developer 2026-11-06: "Record some in game footage to be played in the
classroom, pixelly and fuzzy low rez, using our very old v2 mech model, (you may need to stick lights on it), they drop flares as
they move slowly, gradually fighting their way through killing mostly tanks"; "give them their old machine guns"; "have them walking
through more of the tunnel ... in russian they discuss what they are seeing, do a bit of combat, lose a guy (grappler ambush?) they
get to the end bit and the commander tells them congrats this is the furthest any human has ever penetrated a hive, they despatch
their rookie to take the flight recording back to the surface (fighting and screams build as he leaves), record some footage from
the rookies cockpit POV"; "(this is the volk data)"; "give their mechs suitable russian livery"; "red and black maybe").
Minsk, 1978 (docs/maps/hive_plan.md). Writes data/cutscenes/hive_footage.json: world heights, off the trunk layout's centre line.

  python tools/cutscene/gen_hive_footage.py
  sh tools/cutscene/record_hive_footage.sh
"""
import json
import math
import os
import random

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
lay = json.load(open(os.path.join(ROOT, "data", "zones", "hive_trunk_layout.json"), encoding="utf8"))
random.seed(1978)

line = []  # the centre line: [s, x, floor, z]
s = 0.0
for v in lay["vols"]:
    a, b = v["a"], v["b"]
    if not line:
        line.append((0.0, a[0], v["fy"], a[2]))
    s += math.hypot(b[0] - a[0], b[2] - a[2])
    line.append((s, b[0], v["fy2"], b[2]))


def at_s(q, side=0.0, h=0.0):
    """The floor on the centre line q metres along, side metres right of it, h over it."""
    q = max(0.0, min(q, line[-1][0] - 0.1))
    for i in range(len(line) - 1):
        if line[i + 1][0] >= q:
            p0, p1 = line[i], line[i + 1]
            break
    f = (q - p0[0]) / max(p1[0] - p0[0], 1e-6)
    x, y, z = p0[1] + (p1[1] - p0[1]) * f, p0[2] + (p1[2] - p0[2]) * f, p0[3] + (p1[3] - p0[3]) * f
    dx, dz = p1[1] - p0[1], p1[3] - p0[3]
    n = math.hypot(dx, dz) or 1.0
    return [round(x - dz / n * side, 2), round(y + h, 2), round(z + dx / n * side, 2)]


def s_of(px, pz):
    return min(line, key=lambda p: math.hypot(p[1] - px, p[3] - pz))[0]


def piece_s(i, f=0.0):
    """How far along the line piece i's share f is."""
    p0 = lay["pieces"][i]["o"]
    p1 = lay["pieces"][i + 1]["o"]
    a, b = s_of(p0[0], p0[2]), s_of(p1[0], p1[2])
    return a + (b - a) * f


# THE WAY ROUND (the Developer 2026-11-06: "the guy leaving walks through solid obstacles"): a cutscene has no pathfinding, its paths are
# keyed along the line; so every key is pushed out of the map's hard columns here, and smoothed so it reads as steering round them.
HARD = [(o["c"][0], o["c"][1], o["r"], o["y0"], o["y1"]) for o in lay["solids"]]
HARD += [(m["at"][0], m["at"][2], 40.0, m["at"][1], m["at"][1] + 120.0) for m in lay["mouths"]]


def clear_of(p, margin, height=17.0):
    x, y, z = p
    for _ in range(4):
        for cx, cz, r, y0, y1 in HARD:
            if y + height < y0 or y > y1:
                continue
            dx, dz = x - cx, z - cz
            d = math.hypot(dx, dz)
            if d < r + margin:
                if d < 0.01:
                    dx, dz, d = 1.0, 0.0, 1.0
                x, z = cx + dx / d * (r + margin), cz + dz / d * (r + margin)
    return [round(x, 2), y, round(z, 2)]


def smooth_keys(keys, passes=3):
    for _ in range(passes):
        pts = [k["at"] for k in keys]
        for i in range(1, len(keys) - 1):
            keys[i]["at"] = [round((pts[i - 1][0] + 2 * pts[i][0] + pts[i + 1][0]) / 4, 2), pts[i][1], round((pts[i - 1][2] + 2 * pts[i][2] + pts[i + 1][2]) / 4, 2)]


def steer(keys, margin=13.0):
    """Keys pushed clear, smoothed, and pushed clear again (the smoothing can cut a corner back in)."""
    for k in keys:
        k["at"] = clear_of(k["at"], margin)
    smooth_keys(keys)
    for k in keys:
        k["at"] = clear_of(k["at"], margin)
    return keys


actors, events, flares = [], [], []
SPEED = 8.5  # m/s: walking, slowly
TANK = 21.0
LIVERY = {"main": "#17171a", "trim": "#8c120e", "accent": "#c21a14", "pattern": "solid", "decals": {"l_shoulder": "number", "r_shoulder": "number"}}  # (the regiment's: black and red)


def machine(aid, num, keys, **more):
    a = {"id": aid, "kind": "tsf", "style": "v2", "rifle": "type87", "livery": LIVERY, "number": num, "mid": 10.0, "lamps": True, "stride_k": 2.5, "keys": keys}
    a.update(more)
    actors.append(a)


def squad(prefix, s0, t0, t1, shift, nums=(1, 2, 3, 4)):
    """A loose file walking the line from s0 between t0 and t1, lamps on. Numbers as in the flight: 4 the rookie."""
    forms = {1: (shift + 10, 0), 2: (shift - 22, -24), 3: (shift + 34, -46), 4: (shift - 44, -70)}  # (spread: a clear line past each other)
    out = {}
    for num in nums:
        side, back = forms[num]
        keys = []
        n = max(2, int((t1 - t0) / 1.5))
        for k in range(n + 1):
            t = t0 + (t1 - t0) * k / n
            keys.append({"t": round(t, 2), "at": at_s(s0 + back + SPEED * (t - t0), side), "mode": "ground", "face": "path", "throttle": 0.0})
        steer(keys)
        aid = "%s%d" % (prefix, num)
        machine(aid, num, keys)
        out[num] = aid
    return out


def pos_at(aid, t):
    keys = next(a for a in actors if a["id"] == aid)["keys"]
    ks = [k for k in keys if "at" in k]
    if t <= ks[0]["t"]:
        return ks[0]["at"]
    for a, b in zip(ks, ks[1:]):
        if t <= b["t"]:
            f = (t - a["t"]) / max(b["t"] - a["t"], 1e-6)
            return [a["at"][i] + (b["at"][i] - a["at"][i]) * f for i in range(3)]
    return ks[-1]["at"]


def clear_line(shooter, others, p, t):
    """Nothing of ours within 16 m of the line from this machine to p (the Developer: "make sure they dont shoot into each other")."""
    a = pos_at(shooter, t)
    dx, dz = p[0] - a[0], p[2] - a[2]
    n2 = dx * dx + dz * dz or 1.0
    for o in others:
        if o == shooter:
            continue
        q = pos_at(o, t)
        u = max(0.0, min(1.0, ((q[0] - a[0]) * dx + (q[2] - a[2]) * dz) / n2))
        if math.hypot(a[0] + dx * u - q[0], a[2] + dz * u - q[2]) < 16.0:
            return False
    return True


def fire_clear(tsfs, target_pos, target, tk, dur, n):
    """Up to n of these machines fire, only those with the line clear for the whole burst; the foremost clear one at least."""
    # (not the machine we're riding in: its own tracers would be a fat beam past the lens)
    ok = [m for m in tsfs if clear_line(m, tsfs, target_pos, tk - dur) and clear_line(m, tsfs, target_pos, tk)
          and not (m == "a1" and 19.0 < tk < 27.0) and not (m == "a4" and 27.5 < tk < 35.5)]
    random.shuffle(ok)
    for m in ok[:n]:
        fire(m, target, tk, dur)
    return bool(ok)


def fire(shooter, target, tk, dur):
    events.append({"t": round(tk - dur, 2), "do": "fire", "actor": shooter, "target": target, "dur": round(dur, 2), "rate": 16, "spread": 2.6, "raise": 0.5})


def fight(tsfs, s0, t0, n, t_from, t_to, mouth, gap=(55, 120)):
    """n BETA come out of a side tunnel at the squad at staggered times and go down on the way: mostly Tank-class."""
    i = -1
    made = 0
    while made < n and i < n * 4:
        i += 1
        tk = t_from + (t_to - t_from) * (made + random.random() * 0.6) / n
        lead = s0 + SPEED * (tk - t0)
        g = random.uniform(*gap)
        kind = "soldier" if random.random() < 0.12 else "tank"
        sp = TANK if kind == "tank" else 14.0
        side = random.uniform(-40, 40)
        end = clear_of(at_s(lead + g, side), 6.0, 5.0)
        dur = random.uniform(1.1, 2.0)
        aid = "b%d_%d" % (int(s0), i)
        if not fire_clear(tsfs, end, aid, tk, dur, 2 if random.random() < 0.4 else 1):
            continue  # (nobody has a clear shot at it there: it goes down somewhere else)
        made += 1
        dist = math.hypot(end[0] - mouth[0], end[2] - mouth[2])
        k0 = tk - dist / sp
        actors.append({"id": aid, "kind": kind, "mid": 2.5, "keys": [
            {"t": round(max(k0 - 8.0, t0), 2), "at": mouth, "face": "path"},
            {"t": round(k0, 2), "at": mouth, "face": "path"},
            {"t": round(tk, 2), "at": end, "face": "path"},
            {"t": round(tk + 0.2, 2), "at": [end[0], end[1], end[2]]}]})
        events.append({"t": round(tk, 2), "do": "kill", "actor": aid})


def drop_flares(s0, t0, times):
    for t in times:
        q = s0 + SPEED * (t - t0)
        side = random.uniform(-26, 26)
        fwd, fwd2 = at_s(q, side), at_s(q + 10, side)  # (thrown on ahead, a little to one side)
        vx, vz = (fwd2[0] - fwd[0]) * 1.6 + random.uniform(-6, 6), (fwd2[2] - fwd[2]) * 1.6 + random.uniform(-6, 6)
        flares.append({"t": t, "at": at_s(q, side, 15.0), "floor": at_s(q + 22, side)[1], "v": [round(vx, 1), round(vz, 1)]})


def say(t, line_id, db=0.0):
    events.append({"t": t, "do": "voice", "voice": "res://audio/volk/%s.wav" % line_id, "db": db, "line": line_id})


# --- the walk in: pitch black, talking (A)
A0, A1 = 0.0, 34.0
SA = 215.0
sa = squad("a", SA, A0, A1, -4.0)
drop_flares(SA, A0, [1.5, 7.5, 13.5, 18.0, 25.0, 31.0])
say(1.0, "w1")
say(9.6, "w2")
say(14.0, "w3")
say(17.2, "w4")
say(20.5, "c1")
say(24.8, "c2")
say(28.6, "c3")
MOUTHS = {m["piece"]: m["at"] for m in lay["mouths"]}
fight(list(sa.values()), SA, A0, 12, 21.5, 34.0, MOUTHS[2])

# --- the ambush: past the wreck, the wall comes alive (B)
B0, B1 = 34.0, 49.0
SB = piece_s(7, 0.5)
sb = squad("b", SB, B0, B1, -2.0, (1, 2, 4))
TG = 39.4  # the Grappler-class reaches him
keys = []
for t in (B0, 37.0, TG):
    keys.append({"t": t, "at": at_s(SB - 46 + SPEED * (t - B0), 24), "mode": "ground", "face": "path", "throttle": 0.0})
dead_at = at_s(SB - 46 + SPEED * (TG - B0) + 4, 26)
keys.append({"t": TG + 1.1, "at": dead_at, "mode": "ground", "pitch": -6, "roll": 22})
keys.append({"t": TG + 2.0, "at": dead_at, "mode": "ground", "pitch": -82, "roll": 12})
keys.append({"t": B1, "at": dead_at, "mode": "ground", "pitch": -82, "roll": 12})
machine("b3", 3, keys, lamps_off=TG + 1.5)
wall = at_s(SB - 46 + SPEED * (TG - B0) + 34, 68)
near = at_s(SB - 46 + SPEED * (TG - B0) + 12, 34)
actors.append({"id": "grab", "kind": "grappler", "mid": 8.0, "keys": [
    {"t": 34.0, "at": wall, "face": "b3"}, {"t": 38.0, "at": wall, "face": "b3"}, {"t": TG - 0.2, "at": near, "face": "b3"},
    {"t": 44.4, "at": near, "face": "b3"}, {"t": 44.6, "at": near, "face": "b3"}]})
events.append({"t": TG - 0.4, "do": "slam", "actor": "grab", "side": 1.0})
events.append({"t": TG + 1.4, "do": "boom", "at": dead_at, "size": 11.0})
events.append({"t": 44.4, "do": "kill", "actor": "grab"})
if not fire_clear(list(sb.values()), near, "grab", 44.4, 3.0, 3):
    fire("b1", "grab", 44.4, 3.0)
drop_flares(SB, B0, [34.5, 40.5])
say(34.8, "a1")
say(39.2, "a1s", 1.0)
say(41.4, "a2")
say(45.0, "a3")

# --- deeper: the green, up to the gate (C), and the end of the line (D)
C0, C1 = 49.0, 61.0
R1_END = 106.0
gate_at = lay["gates"][0]["closed"]["o"]
SG = s_of(gate_at[0], gate_at[2])
SC = SG - 70.0 - SPEED * (C1 - C0)
sc = {}
for num, (side, back) in {1: (10, 0), 2: (-22, -18), 4: (-2, -40)}.items():
    keys = []
    for k in range(5):
        t = C0 + (C1 - C0) * k / 4
        keys.append({"t": round(t, 2), "at": at_s(SC + back + SPEED * (t - C0), side), "mode": "ground", "face": "path", "throttle": 0.0})
    hold = at_s(SC + back + SPEED * (C1 - C0), side)
    keys.append({"t": C1 + 0.6, "at": hold, "mode": "ground", "throttle": 0.0})
    if num == 4:  # the rookie stands, then goes back the way they came: leaves the picture before the cockpit shot
        keys.append({"t": 80.2, "at": hold, "mode": "ground", "throttle": 0.0})
        for k in range(1, 5):
            keys.append({"t": 80.2 + k * 0.95, "at": at_s(SC + back + SPEED * (C1 - C0) - 90 * k / 4, side), "mode": "jump", "face": "path", "throttle": 0.8})
    else:
        keys.append({"t": R1_END, "at": hold, "mode": "ground", "throttle": 0.0})
    steer(keys)
    machine("d%d" % num, num, keys)
    sc[num] = "d%d" % num
drop_flares(SC, C0, [49.5, 55.0, 60.0])
flares.append({"t": 70.0, "at": at_s(SG - 90, 22, 15.0), "floor": at_s(SG - 90, 22)[1], "v": [0, 0]})
say(49.6, "g1")
say(54.2, "g2")
say(57.0, "e1")
say(66.2, "e2")
say(68.9, "e3")
say(75.2, "e4")
say(78.2, "e5")

# --- the rookie's cockpit (R): flat out back the way they came, the others dying on the radio behind him
R0, R1 = 82.0, 106.0
CUT_T = 100.3  # (the channel dies with the captain)
RS = 46.0  # m/s
SR = SG - 118.0
R_SIDE = -30.0


def r_q(t):
    return SR - RS * (t - R0)


# what he's leaving: they pour out of the side tunnel and go for the ones at the gate; he goes past it
MR = MOUTHS[12]
for i in range(14):
    t_out = 79.0 + 13.0 * (i + random.random() * 0.7) / 14
    end = clear_of(at_s(SG - 110, random.uniform(-36, 36)), 6.0, 5.0)
    actors.append({"id": "rm%d" % i, "kind": "tank", "mid": 2.5, "keys": [
        {"t": round(t_out - 3.0, 2), "at": MR, "face": "path"}, {"t": round(t_out, 2), "at": MR, "face": "path"},
        {"t": round(t_out + math.hypot(end[0] - MR[0], end[2] - MR[2]) / TANK, 2), "at": end, "face": "path"}]})
# and further on, more of them on their way in, past him
for i in range(9):
    t_meet = R0 + 5.0 + 16.0 * (i + random.random() * 0.7) / 9
    q = r_q(t_meet)
    side = R_SIDE + random.choice((-1, 1)) * random.uniform(24, 55)
    actors.append({"id": "rt%d" % i, "kind": "tank", "mid": 2.5, "keys": [
        {"t": round(t_meet - 4.0 + 6.5 * j / 5, 2), "at": clear_of(at_s(q - 88 + 140 * j / 5, side), 6.0, 5.0), "face": "path"} for j in range(6)]})
say(83.0, "r1")
say(86.4, "r2")
say(89.4, "r3", 1.0)
say(93.0, "r3s", 0.0)  # (the pilots' own death cries, the only screams in it: the Developer: "generic screams sounds start playing, remove them, just have the remaining pilots have death cries")
say(94.8, "r4", -2.0)
say(98.9, "r4s", -1.0)
say(100.8, "r5")


def rail(t, q, side, h, look_q, look_side, look_h, fov, name="", cut=False):
    k = {"t": t, "at": clear_of(at_s(q, side, h), 16.0, 6.0), "look": at_s(look_q, look_side, look_h), "fov": fov, "ease": "linear"}
    if name:
        k["name"] = name
    if cut:
        k["cut"] = True
    return k


def walk_q(s0, t0, t):
    return s0 + SPEED * (t - t0)


def inside(t0_shot, t1_shot, s0, t0, back, side, look_side=None, look_q=100.0, name="", hold_at=None):
    """A cockpit shot (the Developer: "switch between external cams and cockpit cams during the walk up"): from the machine's own
    head, a little ahead of it so its body isn't in the way, a key every 2 s round the line's bends. hold_at: it stops walking then."""
    out = []
    n = max(1, int((t1_shot - t0_shot) / 2.0))
    ls = side if look_side is None else look_side
    for k in range(n + 1):
        t = t0_shot + (t1_shot - t0_shot) * k / n
        tw = min(t, hold_at) if hold_at is not None else t
        q = s0 + back + SPEED * (tw - t0) + 6.0
        out.append(rail(round(t, 2), q, side, 15, q + look_q, ls, 12, 66, name if k == 0 else "", k == 0))
    return out


COCKPITS = []


def shot_in(*a, **k):
    COCKPITS.append([a[0], a[1]])
    return inside(*a, **k)


cam = [
    # THE CAMERA (the Developer: "its very wobbly and shaky"): on rails, world points only
    rail(0.0, walk_q(SA, A0, 0.0) - 112, -6, 19, walk_q(SA, A0, 0.0) + 90, -4, 15, 56, "BEHIND"),
    rail(6.0, walk_q(SA, A0, 6.0) - 112, -6, 19, walk_q(SA, A0, 6.0) + 90, -4, 15, 56),
] + shot_in(6.0, 13.0, SA, A0, -24, -26, name="V2 COCKPIT") + [
    rail(13.0, walk_q(SA, A0, 21.0) + 40, 24, 11, walk_q(SA, A0, 13.0) - 10, -4, 12, 58, "LOW", True),
    rail(20.0, walk_q(SA, A0, 21.0) + 40, 24, 11, walk_q(SA, A0, 20.0) - 10, -4, 12, 58),
] + shot_in(20.0, 25.5, SA, A0, 0, 6, look_side=-30, name="V1 COCKPIT") + [
    rail(25.5, walk_q(SA, A0, 25.5) - 12, 62, 20, walk_q(SA, A0, 25.5) + 44, -10, 12, 52, "SIDE", True),
    rail(28.4, walk_q(SA, A0, 28.4) - 12, 62, 20, walk_q(SA, A0, 28.4) + 44, -10, 12, 52),
] + shot_in(28.4, 34.0, SA, A0, -70, -48, name="V4 COCKPIT") + shot_in(34.0, 39.0, SB, B0, -46, 24, look_side=74, look_q=70.0, name="V3 COCKPIT") + [
    # the ambush: from behind the file, the wall on the right
    rail(39.0, walk_q(SB, B0, 39.0) - 96, -22, 18, walk_q(SB, B0, 39.0) - 6, 26, 8, 58, "AMBUSH", True),
    rail(45.2, walk_q(SB, B0, 40.0) - 90, -22, 18, walk_q(SB, B0, 39.0) - 6, 26, 8, 58),
] + shot_in(45.2, 49.0, SB, B0, 0, 8, name="V1 COCKPIT") + shot_in(49.0, 54.2, SC, C0, -40, -2, name="V4 COCKPIT") + [
    # the green, held still ahead of them
    rail(54.2, SG - 40, 26, 20, walk_q(SC, C0, 54.2) - 20, 0, 14, 56, "DEEP", True),
    rail(61.0, SG - 40, 26, 20, walk_q(SC, C0, 60.0) - 20, 0, 14, 56),
    # over their shoulders, the gate
    rail(61.0, SG - 165, -14, 34, SG - 40, 0, 12, 60, "GATE", True),
    rail(68.8, SG - 160, -14, 34, SG - 40, 0, 12, 60),
] + shot_in(68.8, 75.0, SC, C0, 0, 10, name="V1 COCKPIT", look_side=0, look_q=70.0, hold_at=C1) + [
    rail(75.0, SG - 158, -14, 34, SG - 40, 0, 12, 60, "GATE", True),
    rail(82.0, SG - 150, -14, 34, SG - 40, 0, 12, 60),
]
# the cockpit: a key a second round the line's bends and drops, nothing tied to a machine
t = R0
first = True
while t <= R1 + 0.01:
    # (he hops the slab pile that sits on this line, 8-14 s in)
    hop = max(0.0, min(1.0, min(t - 89.5, 96.5 - t) / 2.0))
    cam.append(rail(round(t, 2), r_q(t), R_SIDE, 26 + 50 * hop, r_q(t + 3.0), R_SIDE, 22 + 22 * hop, 62, "COCKPIT" if first else "", first))
    first = False
    t += 1.0
# (his run steers round what's in the way, smoothly: nothing to clip through, no jerks)
run = [k for k in cam if k["t"] >= R0 and k is not None][-int(R1 - R0) - 1:]
smooth_keys(run, 3)
for k in run:
    k["at"] = clear_of(k["at"], 14.0, 6.0)

data = {
    "title": "The Volk Data (classroom)",
    "about": "Minsk, 1978: the Volk regiment's flight recording, the deepest anyone has been in a Hive. Written by tools/cutscene/gen_hive_footage.py; recorded for the classroom's wall screen by tools/cutscene/record_hive_footage.sh.",
    "zone": "hive_trunk", "heights": "world", "origin": [0, 0], "length": R1, "fps": 24, "filter": "clean", "tod": "night", "tracer_width": 0.55,
    "cockpit_spans": COCKPITS + [[R0, R1]], "cam_lamp_from": R0, "cut_t": CUT_T,
    "actors": actors, "events": sorted(events, key=lambda e: e["t"]), "flares": flares, "camera": cam,
}
json.dump(data, open(os.path.join(ROOT, "data", "cutscenes", "hive_footage.json"), "w", encoding="utf8", newline="\n"), ensure_ascii=False, separators=(",", ":"))
worst = 1e9
for a in actors:
    if a["kind"] == "tsf":
        tl = a["keys"]
        for k0, k1 in zip(tl, tl[1:]):
            for u in range(5):
                x = k0["at"][0] + (k1["at"][0] - k0["at"][0]) * u / 5
                z = k0["at"][2] + (k1["at"][2] - k0["at"][2]) * u / 5
                y = k0["at"][1]
                for cx, cz, r, y0, y1 in HARD:
                    if y + 17.0 >= y0 and y <= y1:
                        worst = min(worst, math.hypot(x - cx, z - cz) - r)
print("the machines' closest pass to anything hard: %.1f m clear" % worst)
print("the volk data: %.0f s, %d actors, %d events, %d flares" % (R1, len(actors), len(events), len(flares)))


# THE SUBTITLES (the Developer: "add subtitles"): English, a colour a speaker, burnt in after the picture's ruined so they stay readable
SUBS = {
    "w1": ("V2", "Comrade Captain, these walls... This isn't rock. They're like plates. Like someone laid them here."),
    "w2": ("V1", "I see it. Keep the recorders running. Record every metre."),
    "w3": ("V3", "It's so quiet... Where did they all go?"),
    "w4": ("V4", "The flare's burning out. Dropping another one."),
    "c1": ("V2", "Contact! Tank-class, dead ahead! A lot of them!"),
    "c2": ("V1", "Fire at will! Conserve your ammunition!"),
    "c3": ("V4", "They just keep coming out of the dark!"),
    "a1": ("V3", "There's something in the wall... It's moving. The wall..."),
    "a2": ("V2", "Three! Volk-3, answer me! Three!"),
    "a3": ("V1", "He's gone. Don't stop. Keep moving."),
    "g1": ("V4", "The walls are glowing... Green. Do you see it?"),
    "g2": ("V2", "What is this place...?"),
    "e1": ("V1", "Halt. That's it. There's no way through. Well, comrades, congratulations. No human being has ever made it this deep."),
    "e2": ("V2", "Congratulations... Hah."),
    "e3": ("V1", "Volk-4, you've got the most fuel. Take the recorder data and get back to the surface. That's an order."),
    "e4": ("V4", "Comrade Captain, I'm not leaving you here!"),
    "e5": ("V1", "Without that recording, all of this was for nothing. Go! Now!"),
    "r1": ("V2", "Side tunnel! They're coming out of it! Hundreds of them!"),
    "r2": ("V1", "Hold them! Give the boy time to get away!"),
    "r3": ("V2", "They're on me! Get them off! Get them off!"),
    "r4": ("V1", "Volk-4... Make it out, son."),
    "r5": ("V4", "I'll make it. I'll make it... I'll make it."),
}
COLS = {"V1": "&H00FFFFFF", "V2": "&H0060D8FF", "V3": "&H00FFD890", "V4": "&H0080FF90"}  # (ASS colours are BGR: white, amber, pale blue, green)
WRAP = 50


def stamp(t):
    return "%d:%02d:%05.2f" % (int(t // 3600), int(t // 60 % 60), t % 60)


def wrap(text):
    lines, cur = [], ""
    for w in text.split():
        if cur and len(cur) + 1 + len(w) > WRAP:
            lines.append(cur)
            cur = w
        else:
            cur = (cur + " " + w).strip()
    if cur:
        lines.append(cur)
    return lines


import wave
ass = ["[Script Info]", "ScriptType: v4.00+", "PlayResX: 720", "PlayResY: 288", "ScaledBorderAndShadow: yes", "", "[V4+ Styles]",
       "Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding",
       "Style: S,Arial,24,&H00FFFFFF,&H00FFFFFF,&H00000000,&H80000000,-1,0,0,0,100,100,0,0,1,2,0,2,12,12,6,1", "", "[Events]",
       "Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text"]
for e in data["events"]:
    if e["do"] != "voice" or e["line"] not in SUBS:
        continue
    who, text = SUBS[e["line"]]
    w = wave.open(os.path.join(ROOT, "audio", "volk", e["line"] + ".wav"))
    dur = w.getnframes() / w.getframerate()
    lines = wrap(text)
    pages = [lines[i:i + 2] for i in range(0, len(lines), 2)]
    total = sum(len(" ".join(p)) for p in pages)
    t = float(e["t"])
    for pg in pages:
        d = (dur + 0.4) * len(" ".join(pg)) / total
        ass.append("Dialogue: 0,%s,%s,S,,0,0,0,,{\\c%s&}%s" % (stamp(t), stamp(t + d), COLS[who], "\\N".join(pg)))
        t += d
os.makedirs(os.path.join(ROOT, "assets", "iso", "video", "src"), exist_ok=True)
open(os.path.join(ROOT, "assets", "iso", "video", "src", "class_hive.ass"), "w", encoding="utf8", newline="\n").write("\n".join(ass) + "\n")
