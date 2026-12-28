# NDIV PRE-ALPHA (the Developer 2026-12-15: "re-record the welcome back TSF forefront thing but this time 'NDIV pre-alpha', 3
# TSF models all doing ... the heroic pose, and some female pilots in the new hardsuit doing the various mixamo dance anims"):
# writes data/cutscenes/ndiv_prealpha.json (9:16) and ndiv_prealpha_tw.json (16:9). The Hive (coast)'s plain as THE HIVE DANCE
# (gen_hive_dance.py); five pilots at their own size on a low stage with the words on its front, each on a dance of her own, then
# together; three machines behind them on Mixamo's Victory (assets/anim/dance/victory.json: mixamo_dance_keys.py off
# C:\Claude Code\Asset Packs Purchased\mixamo\Victory.fbx), both fists up.
#   python -I tools/dance/gen_ndiv_prealpha.py
# Record: CS=ndiv_prealpha sh tools/dance/record_hive_dance_short.sh deliverables/youtube/shorts/ndiv_prealpha
#         CS=ndiv_prealpha_tw RES=1920x1080 sh tools/dance/record_hive_dance_short.sh deliverables/twitter/ndiv_prealpha
import json, os, random
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "data", "cutscenes")
LENGTH = 32.0
ORIGIN_Z = 2300.0
SYNC1, SOLO, SYNC2 = 0.0, 8.0, 20.0
# the machines: (id, style, livery, x, z); EXcaliburK117's three only (the Developer 2026-12-15: "dont include the non-excal
# models, just use his F4, his F15 and shiranui")
TSFS = [("f15", "f15", "UN BLUE", -13.0, -27.0), ("t94", "t94", "RED ACE", 0.0, -23.0), ("f4", "f4", "IMPERIAL WHITE", 13.0, -27.0)]
VIC_IN, VIC_LOOP0, VIC_LOOP1, VIC_BLEND = 0.9, 1.6, 5.8, 0.6  # (s into the clip: the fists go up, held and twisting, still up)
# the pilots: (id, hair, hair colour, skin, eyes, solo clip, from)
PILOTS = [
    ("p1", "ponytail", "#1c1a1c", 1, "#4a8fd0", "bubble_dance", 0.0),
    ("p2", "twintails", "#c9a24a", 0, "#3f9d6a", "funnydancing_03", 0.0),
    ("p3", "bob", "#7a2a24", 0, "#c9862a", "cherish_pop_dance", 3.0),
    ("p4", "spacebuns", "#3b2a22", 3, "#6b4a32", "bass_beats", 0.0),
    ("p5", "braid", "#8a5a34", 1, "#5a78c8", "gangnam_groove", 4.0),
]
def victory():
    segs = [{"t": 0.0, "clip": "victory", "from": VIC_IN, "speed": 1.0, "blend": 0.3}]
    t = VIC_LOOP1 - VIC_IN - VIC_BLEND
    while t < LENGTH:
        segs.append({"t": round(t, 3), "clip": "victory", "from": VIC_LOOP0, "speed": 1.0, "blend": VIC_BLEND})
        t += VIC_LOOP1 - VIC_LOOP0 - VIC_BLEND
    return segs
def cast(tsfs, spots):
    actors = []
    for n, (aid, style, liv, x, z) in enumerate(tsfs):
        key = {"at": [x, 0, z], "face": "yaw", "yaw": 180, "mode": "ground"}
        a = {"id": aid, "kind": "tsf", "style": style, "number": n + 1, "mid": 10, "unarmed": True, "keys": [dict(key, t=0), dict(key, t=LENGTH)], "dance": victory()}
        if liv:
            a["livery"] = liv
        actors.append(a)
    for pid, hair, col, skin, eyes, solo, frm in PILOTS:
        key = {"at": spots[pid], "face": "yaw", "yaw": 180}
        actors.append({"id": pid, "kind": "pilot", "mid": 0.9, "keys": [dict(key, t=0), dict(key, t=LENGTH)],
            "look": {"body": "female", "set4_hair": hair, "hair": col, "hair_tint": True, "skin": skin, "eyes": eyes},
            "dance": [{"t": SYNC1, "clip": "gangnam_groove", "from": 0.0, "speed": 1.0, "blend": 0.5, "travel": 0.25},
                      {"t": SOLO, "clip": solo, "from": frm, "speed": 1.0, "blend": 0.7, "travel": 0.25},
                      {"t": SYNC2, "clip": "cherish_pop_dance", "from": 0.0, "speed": 1.0, "blend": 0.7, "travel": 0.25}]})
    return actors
COL = {"col": "#6e6a63", "rim": "#3a3c40", "rim_h": 0.12}
# the X cut: five abreast in a shallow V on one stage; the Short: three in front, two behind on a step (a 9:16 frame is narrow)
H, STEP = 1.5, 0.75
SPOT_T = {"p1": [-2.7, H, -0.9], "p2": [-1.35, H, -0.1], "p3": [0.0, H, 0.7], "p4": [1.35, H, -0.1], "p5": [2.7, H, -0.9]}
SLABS_T = [dict(COL, at=[0, H, -0.2], size=[8.4, 3.6], text="NDIV pre-alpha", text_h=1.0, text_col="#ffd23c")]
SPOT_S = {"p1": [-1.55, H, 0.5], "p2": [-0.85, H + STEP, -1.3], "p3": [0.0, H, 0.7], "p4": [0.85, H + STEP, -1.3], "p5": [1.55, H, 0.5]}
SLABS_S = [dict(COL, at=[0, H, 0.5], size=[5.2, 2.2], text="NDIV pre-alpha", text_h=0.58, text_col="#ffd23c"),
           dict(COL, at=[0, H + STEP, -1.5], size=[4.2, 1.8])]
TSFS_S = [("f15", "f15", "UN BLUE", -10.0, -32.0), ("t94", "t94", "RED ACE", 0.0, -23.0), ("f4", "f4", "IMPERIAL WHITE", 10.0, -32.0)]
camera_s = [
    {"t": 0.0, "name": "all of them", "at": [0, 2.1, 10.6], "look": [0, 5.0, -3], "fov": 58, "cut": True, "ease": "linear"},
    {"t": 8.0, "at": [0, 1.9, 9.2], "look": [0, 4.9, -3], "fov": 59, "ease": "linear"},
    {"t": 8.0, "name": "along the pilots", "at": [-2.4, 2.7, 5.4], "look": [-0.9, 3.3, -0.5], "fov": 50, "cut": True, "ease": "linear"},
    {"t": 14.0, "at": [2.4, 2.7, 5.4], "look": [0.9, 3.3, -0.5], "fov": 50, "ease": "linear"},
    {"t": 14.0, "name": "up at the machines", "at": [-5.0, 2.4, 6.5], "look": [0.5, 8.6, -20], "fov": 56, "cut": True, "ease": "linear"},
    {"t": 20.0, "at": [5.0, 2.4, 6.5], "look": [-0.5, 8.6, -20], "fov": 56, "ease": "linear"},
    {"t": 20.0, "name": "the crane", "at": [0, 6.8, 12.6], "look": [0, 6.4, -5], "fov": 62, "cut": True, "ease": "smooth"},
    {"t": 25.0, "at": [0, 2.2, 10.0], "look": [0, 5.0, -3], "fov": 59, "ease": "smooth"},
    {"t": LENGTH, "at": [0, 1.9, 9.2], "look": [0, 4.9, -3], "fov": 60, "ease": "smooth"},
]
camera_t = [
    {"t": 0.0, "name": "all of them", "at": [0, 2.1, 10.6], "look": [0, 4.7, -3], "fov": 50, "cut": True, "ease": "linear"},
    {"t": 8.0, "at": [0, 1.9, 9.2], "look": [0, 4.6, -3], "fov": 51, "ease": "linear"},
    {"t": 8.0, "name": "along the pilots", "at": [-3.2, 2.5, 5.0], "look": [-1.4, 3.3, -1.0], "fov": 42, "cut": True, "ease": "linear"},
    {"t": 14.0, "at": [3.2, 2.5, 5.0], "look": [1.4, 3.3, -1.0], "fov": 42, "ease": "linear"},
    {"t": 14.0, "name": "up at the machines", "at": [-7.0, 2.4, 5.5], "look": [0.5, 9.2, -23], "fov": 46, "cut": True, "ease": "linear"},
    {"t": 20.0, "at": [7.0, 2.4, 5.5], "look": [-0.5, 9.2, -23], "fov": 46, "ease": "linear"},
    {"t": 20.0, "name": "the crane", "at": [0, 5.6, 13.0], "look": [0, 5.9, -5], "fov": 54, "cut": True, "ease": "smooth"},
    {"t": 25.0, "at": [0, 2.2, 10.2], "look": [0, 4.7, -3], "fov": 50, "ease": "smooth"},
    {"t": LENGTH, "at": [0, 1.9, 9.0], "look": [0, 4.6, -3], "fov": 51, "ease": "smooth"},
]
# THE SHOW (the Developer 2026-12-15: "then add some fireworks going off , etc"): night, the stage and the machines lit, shells
# over and behind them, spark fountains at the stage's ends, confetti on the opening and the finale (scripts/stage_fireworks.gd)
SHELL_COLS = [("#ff5a4a", "#ffd27a"), ("#5ab4ff", "#ffffff"), ("#ffd23c", "#ff9a3c"), ("#b07aff", "#ff8af0"), ("#6aff9a", "#ffffff"), ("#ff7ac0", "#ffd27a")]
def show(wide, seed):
    rng = random.Random(seed)
    fw, t, n = [], 0.15, 0
    while t < LENGTH + 0.2:
        x = rng.uniform(16, wide) * (1 if n % 2 else -1) if n % 3 else rng.uniform(-14, 14)
        kind = ["peony", "peony", "willow", "peony", "ring"][n % 5]
        c = SHELL_COLS[n % len(SHELL_COLS)] if kind != "willow" else ("#ffcf70", "#ffe9b0")
        fw.append({"t": round(t, 2), "at": [round(x, 1), round(rng.uniform(40, 66), 1), round(rng.uniform(-95, -75), 1)], "r": round(rng.uniform(13, 20), 1), "kind": kind, "col": c[0], "col2": c[1]})
        t += rng.uniform(0.2, 0.42) if t > 25.5 or t < 1.2 else rng.uniform(0.55, 0.95)
        n += 1
    return fw
def extras(fx, fz, w):
    fo = [{"t": t, "dur": d, "at": [s * fx, H, fz], "h": 2.3} for s in (-1, 1) for t, d in ((0.0, 4.0), (8.0, 2.5), (20.0, 12.0))]
    co = [{"t": t, "dur": d, "at": [0, 0, 1.5], "size": [w, 8.5, 9], "n": 420} for t, d in ((-6.0, 9.0), (21.0, 11.0))]
    return fo, co
def lights(w):
    return [{"at": [-w * 0.6, 5.5, 6.5], "color": "#ffe2c0", "energy": 3.4, "range": 13}, {"at": [w * 0.6, 5.5, 6.5], "color": "#cfe0ff", "energy": 3.4, "range": 13},
            {"at": [-15, 9, -9], "color": "#8ab8ff", "energy": 6.0, "range": 38}, {"at": [15, 9, -9], "color": "#ffd0a0", "energy": 6.0, "range": 38},
            {"at": [0, 4, -11], "color": "#ffffff", "energy": 4.0, "range": 26}]
base = {"zone": "hive_naval", "origin": [0, ORIGIN_Z], "length": LENGTH, "fps": 30, "tod": "night", "glow": 0.7, "props": True, "filter": "clean",
        "events": []}
for name, title, cam, act, sl in [("ndiv_prealpha", "NDIV PRE-ALPHA (SHORT)", camera_s, cast(TSFS_S, SPOT_S), SLABS_S),
                                  ("ndiv_prealpha_tw", "NDIV PRE-ALPHA (X)", camera_t, cast(TSFS, SPOT_T), SLABS_T)]:
    short = name == "ndiv_prealpha"
    fo, co = extras(2.35 if short else 3.9, 1.35, 7.0 if short else 14.0)
    cs = dict(base, title=title, about="Three machines with their fists up, five pilots dancing on a stage in front (the Developer "
              "2026-12-15). Generated by tools/dance/gen_ndiv_prealpha.py: edit there.", actors=act, slabs=sl, camera=cam, fireworks=show(30 if short else 70, 5), fountains=fo, confetti=co, lights=lights(6.0 if short else 9.0))
    json.dump(cs, open(os.path.join(OUT, name + ".json"), "w", encoding="utf8"), indent=1)
    print("wrote", name)
