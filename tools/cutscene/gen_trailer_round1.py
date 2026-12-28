"""The BEACHHEAD trailer (docs/trailer/beachhead_trailer_plan.md), cut to 'Fighting for Those we Love' (0:00-2:52).

Writes data/cutscenes/trailer_beachhead.json. Play it in the CUTSCENES viewer (N for notes), record it with
--cs-movie. The lines, faces and voices come from data/cutscenes/trailer/script.json.

Scene-local metres: origin [0, 8000] = the strand's middle (BEACHHEAD's BEACH); +z is out to sea (the carrier ~4.6 km
out at z 4600), -z inland toward the Hive (the bluff ~ -1500, the Fort-class line -2500 .. -4500). Over the sea a
height is above the water (Cutscene.world: Terrain.surface); "abs" actors (the ships, the machines on the deck) take
absolute heights, the sea at 0.

    python tools/cutscene/gen_trailer.py
"""
import json
import math
import os

ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", ".."))
SCRIPT = json.load(open(os.path.join(ROOT, "data/cutscenes/trailer/script_round1.json"), encoding="utf8"))
OUT = os.path.join(ROOT, "data/cutscenes/trailer_beachhead_round1.json")
FACES = "res://assets/cutscenes/trailer/faces/"
VO = "res://assets/cutscenes/trailer/vo/"

LENGTH = 172.0
CARRIER = (0.0, 4600.0)
DECK = 32.0

actors, events, camera = [], [], []


def key(t, at, **kw):
    k = {"t": round(t, 3), "at": [round(v, 2) for v in at]}
    k.update(kw)
    return k


def ev(t, do, **kw):
    e = {"t": round(t, 3), "do": do}
    e.update(kw)
    events.append(e)
    return e


def _front(at, look):
    """The Developer 2026-11-07: "dont record from behind the TSF since we cant see anything, use various frontal camera
    angles". A chase camera behind its machine (offset back > 0) goes round to the front (back < 0), and what it looked
    at ahead of the machine becomes the machine itself (a little behind its middle, so the shot frames its front)."""
    if isinstance(at, dict) and at.get("offset", [0, 0, 0])[2] > 0:
        ox, oy, oz = at["offset"]
        at = {"actor": at["actor"], "offset": [ox, oy, -max(oz, 10.0) * 1.2]}
        if isinstance(look, dict) and look.get("actor") == at["actor"]:
            lx, ly, lz = look["offset"]
            look = {"actor": at["actor"], "offset": [lx * 0.2, min(ly, 10.0), 18.0]}
        elif isinstance(look, list):  # (a point out ahead of it: behind the camera now; frame the machine)
            look = {"actor": at["actor"], "offset": [0, 9, 10.0]}
    return at, look


def shot(t0, t1, at0, look0, at1=None, look1=None, name="", fov=50.0, fov1=None, shake=0.0, roll=0.0, ease="linear"):
    """A shot from t0 to t1: a hard cut in, then a move from (at0, look0) to (at1, look1)."""
    at0, look0 = _front(at0, look0)
    if at1 is not None:
        at1, look1 = _front(at1, look1 if look1 is not None else look0)
    camera.append({"t": round(t0, 3), "name": name, "at": at0, "look": look0, "fov": fov, "cut": True, "shake": shake, "roll": roll, "ease": ease})
    camera.append({"t": round(t1 - 0.001, 3), "at": at1 if at1 is not None else at0, "look": look1 if look1 is not None else look0,
                   "fov": fov1 if fov1 is not None else fov, "shake": shake, "roll": roll, "ease": ease})


def chase(actor, off):
    return {"actor": actor, "offset": off}


# --- The cast -----------------------------------------------------------------------------------------------------

ACE_LIV = {"main": "#5e8f3c", "trim": "#27301f", "accent": "#e8c43a", "pattern": "solid", "decals": {"chest": "frog", "l_shoulder": "number"}}
GIRLS = [  # id, number, livery, deck pad (x, z off the carrier's middle)
    ("kagari", 1, "KAGEROU SLATE", (-25, -56)),
    ("tsukikage", 2, "KAGEROU SLATE", (25, -56)),
    ("hayabusa", 3, "KAGEROU SLATE", (-25, 0)),
    ("ace", 4, ACE_LIV, (25, 0)),
    ("shirasagi", 5, "IMPERIAL WHITE", (-25, 56)),
    ("kogarashi", 6, "IMPERIAL WHITE", (25, 56)),
    ("ibuki", 7, "IMPERIAL WHITE", (-25, 112)),
    ("shigure", 8, "IMPERIAL WHITE", (25, 112)),
]

# The carrier, the battleships, the landing craft (the game's own models, on the water).
actors.append({"id": "carrier", "kind": "model", "scene": "res://assets/naval/tsf_carrier/tsf_carrier.glb", "abs": True, "mid": 30,
               "keys": [key(0, (CARRIER[0], 0, CARRIER[1]), face="yaw", yaw=0), key(LENGTH, (CARRIER[0], 0, CARRIER[1] - 300))]})
for i, (x, z) in enumerate([(-900, 3600), (1000, 3900), (-2200, 4200)]):
    actors.append({"id": f"bb{i}", "kind": "model", "scene": "res://assets/naval/battleship/battleship.glb", "abs": True, "mid": 20,
                   "keys": [key(0, (x, 0, z), face="yaw", yaw=90 if x < 0 else -90), key(LENGTH, (x, 0, z - 200))]})
for i in range(6):
    x = -900 + i * 360
    actors.append({"id": f"lc{i}", "kind": "model", "scene": "res://assets/naval/landing_craft/landing_craft.glb", "abs": True, "mid": 3,
                   "vc": "metal", "hide": ["Craft_LOD"], "hull": [5.7, 23.0],
                   "keys": [key(0, (x, 0, 2600 + (i % 2) * 180), face="path"), key(70, (x + 20, 0, 420 + (i % 3) * 40)),
                            key(LENGTH, (x + 20, 0, 400 + (i % 3) * 40))]})

# The girls' and Ace's machines on the deck, then the launch and the run in over the water (abs: the deck's height).
SEA_RUN = {}
for idx, (gid, num, liv, (px, pz)) in enumerate(GIRLS):
    cx, cz = CARRIER[0] + px, CARRIER[1] + pz
    launch = 54.0 + idx * 0.5  # (one after another off the deck, on Kurenai's "Launch." ~54)
    lane = -560 + idx * 160
    a = {"id": f"{gid}_sea", "kind": "tsf", "style": "k89", "livery": liv, "number": num, "mid": 9, "abs": True,
         "keys": [key(0, (cx, DECK, cz), face="yaw", yaw=0, mode="ground"),
                  key(launch, (cx, DECK, cz), mode="ground"),
                  key(launch + 1.2, (cx + (lane - cx) * 0.08, DECK + 26, cz - 120), mode="jump", face="path", ease="in"),
                  key(launch + 4.0, (cx + (lane - cx) * 0.5, 14, cz - 700), mode="noe", pitch=-14),
                  key(64.5, (lane, 9, 1100 - idx * 40), mode="noe", pitch=-16),
                  key(69.0, (lane * 0.9, 12, 120 - idx * 20), mode="noe", pitch=-12),
                  key(70.0, (lane * 0.9, 14, 20 - idx * 20), show=0)]}
    if gid == "ace":
        a["sword"] = "one"
    actors.append(a)
    SEA_RUN[gid] = a

# On the beach (heights off the ground). Each girl's spot on the line; Ace in the middle.
BEACH = {"kagari": (-120, -260), "tsukikage": (140, -240), "hayabusa": (-40, -200), "ace": (20, -180),
         "shirasagi": (-300, -320), "kogarashi": (300, -300), "ibuki": (-220, -150), "shigure": (220, -160)}
LAND = {}
for gid, num, liv, _p in GIRLS:
    bx, bz = BEACH[gid]
    a = {"id": gid, "kind": "tsf", "style": "k89", "livery": liv, "number": num, "mid": 9,
         "keys": [key(0, (bx, 0, bz + 600), show=0, face="yaw", yaw=0, mode="ground"),
                  key(69.99, (bx, 30, bz + 300), show=0, mode="jump"),
                  key(70.0, (bx, 30, bz + 260), show=1, mode="jump", face="path"),
                  key(72.5, (bx, 0, bz), mode="ground", face="yaw", yaw=0),
                  key(120.0, (bx, 0, bz + 30), mode="ground")]}
    if gid == "ace":
        a["sword"] = "one"
    actors.append(a)
    LAND[gid] = a

# Ibuki goes down (103: "I can't feel my legs"): knocked flat at 100.5, on her back.
LAND["ibuki"]["keys"][-1:] = [key(97.6, (-220, 0, -140), mode="ground"),
                              key(98.2, (-226, 1.5, -128), mode="ground", pitch=78, ease="out"),
                              key(120.0, (-226, 1.5, -128), pitch=78)]

# The TSAs: four A-6s wading ashore, an A-10 on the strand (its rotaries: "fire" from its hips).
for i, x in enumerate([-520, -380, 360, 520]):
    actors.append({"id": f"a6_{i}", "kind": "a6", "seabed": True, "mid": 8,
                   "keys": [key(0, (x, 0, 300 + i * 25), face="yaw", yaw=0), key(70, (x, 0, 60 + i * 10)),
                            key(95, (x, 0, -20 + i * 10)), key(LENGTH, (x, 0, -30 + i * 10))]})
actors.append({"id": "a10", "kind": "tsf", "style": "a10", "livery": "default", "number": 1, "mid": 12,
               "keys": [key(0, (420, 0, -60), face="yaw", yaw=0, mode="ground"), key(LENGTH, (420, 0, -60))]})

# The BETA: the tide on the strand and the bluff, thickening; the Fort-class line inland (asleep, standing), and THE
# Fort that wakes and strides down onto the beachhead (fort), Ace's.
actors += [
    {"id": "tide", "kind": "herd", "beta": "tank", "count": 700, "area": [900, 260], "wander": 8,
     "attrition": [[72, 120, 0.25]],
     "keys": [key(0, (0, 0, -900), face="yaw", yaw=180), key(60, (0, 0, -760), face="path"), key(120, (0, 0, -420)), key(LENGTH, (0, 0, -330))]},
    {"id": "tide_near", "kind": "herd", "beta": "tank", "count": 260, "area": [520, 90], "wander": 5,
     "attrition": [[74, 125, 0.3]],
     "keys": [key(0, (0, 0, -520), face="yaw", yaw=180), key(70, (0, 0, -420), face="path"), key(125, (0, 0, -300)), key(LENGTH, (0, 0, -270))]},
    {"id": "grapplers", "kind": "herd", "beta": "grappler", "count": 70, "area": [600, 140],
     "attrition": [[80, 125, 0.3]],
     "keys": [key(0, (0, 0, -760), face="yaw", yaw=180), key(70, (0, 0, -620), face="path"), key(125, (0, 0, -420)), key(LENGTH, (0, 0, -380))]},
    {"id": "destroyers", "kind": "herd", "beta": "destroyer", "count": 40, "area": [700, 160],
     "keys": [key(0, (0, 0, -1300), face="yaw", yaw=180), key(90, (0, 0, -1050), face="path"), key(130, (0, 0, -600)), key(LENGTH, (0, 0, -520))]},
    {"id": "lasers", "kind": "herd", "beta": "laser", "count": 24, "area": [1400, 250],
     "keys": [key(0, (0, 0, -1900), face="yaw", yaw=180), key(LENGTH, (0, 0, -1850))]},
]
for i, (x, z) in enumerate([(500, -3100), (-800, -4500), (2600, -3400), (-2500, -3000), (-2000, -4100)]):
    actors.append({"id": f"fort_far{i}", "kind": "fort", "mid": 30, "keys": [key(0, (x, 0, z), face="yaw", yaw=180 + (i * 17 % 40 - 20)), key(LENGTH, (x, 0, z))]})
actors.append({"id": "fort", "kind": "fort", "mid": 32,
               "keys": [key(0, (-140, 0, -1650), face="yaw", yaw=180), key(112, (-140, 0, -1650), face="yaw", yaw=180),
                        key(150, (-80, 0, -560), face="path"), key(LENGTH, (-80, 0, -540))]})

# --- The lines (faces over the top right; the voice on its own channel) ----------------------------------------------

ACCENT = {"kagari": "#ff7a7a", "tsukikage": "#9fb4ff", "hayabusa": "#ffad5c", "kurenai": "#c49cff", "shirasagi": "#b48cff",
          "kogarashi": "#ff8a50", "ibuki": "#e8b060", "shigure": "#60d0d8", "ace": "#9ccf4a", "a6_pilot": "#7fc8b8", "a10_pilot": "#c9a86a"}
PLATE = {"kagari": "TAKA 1 - KAGARI", "tsukikage": "TAKA 2 - TSUKIKAGE", "hayabusa": "TAKA 3 - HAYABUSA", "ace": "TAKA 4 - ACE",
         "kurenai": "CAPTAIN KURENAI", "shirasagi": "SHIRASAGI", "kogarashi": "KOGARASHI", "ibuki": "IBUKI", "shigure": "SHIGURE",
         "a6_pilot": "WADATSUMI 2", "a10_pilot": "THUNDERBOLT 1"}
FLASH_PLATE = {"kagari": "KAGARI", "tsukikage": "TSUKIKAGE", "shigure": "SHIGURE", "ace": "ACE"}
FRAME = {"kagari_flashback": ([0.5, 0.27], [1.9, 2.0]), "tsukikage_flashback": ([0.5, 0.27], [1.8, 1.9]),
         "shigure_flashback": ([0.5, 0.3], [1.6, 1.7]), "ace_flashback": ([0.33, 0.3], [1.7, 1.8])}
vo_len = {}
try:
    vo_len = json.load(open(os.path.join(ROOT, "assets/cutscenes/trailer/vo/lengths.json"), encoding="utf8"))
except OSError:
    pass
LINES = sorted(SCRIPT["lines"], key=lambda l: l["t"])
for li, ln in enumerate(LINES):
    who = ln["who"]
    fb = ln.get("style") == "flashback"
    secs = vo_len.get(ln["id"], max(2.5, len(ln["en"]) / 15.0)) + 0.9
    if li + 1 < len(LINES):
        secs = min(secs, LINES[li + 1]["t"] - ln["t"] - 0.15)
    mood = "flashback" if fb else ln.get("face", "combat")
    e = ev(ln["t"], "face", secs=round(secs, 2), image=FACES + f"{who}_{mood}.png", who=(FLASH_PLATE if fb else PLATE)[who],
           accent=ACCENT[who], text=ln["en"], shake=0 if fb or mood == "calm" else 3)
    # (framing in the inset: the cockpit faces sit in the middle top; the flashbacks are wider scenes, pushed in on the face)
    e["focus"], e["zoom"] = FRAME.get(f"{who}_{mood}", ([0.5, 0.4], [1.12, 1.2]))
    if fb:
        e["style"] = "flashback"
    ev(ln["t"] + 0.25, "voice", voice=VO + ln["id"] + ".ogg", secs=round(secs - 0.6, 2), db=0.0)

ev(0.0, "music", file="res://assets/cutscenes/music/fighting_for_those_we_love.mp3", **{"from": 0.0}, dur=LENGTH, db=-3.0, fade=0.0,
   fade_out=6.0, duck=7.0)

# --- The shots ------------------------------------------------------------------------------------------------------

C = CARRIER
ev(0.0, "fx", kind="bars", dur=LENGTH, size=0.09)
ev(0.0, "fx", kind="fade", dur=3.0, ramp=3.0, out=True)
ev(4.0, "card", text="1998\nTHE HIVE COAST", secs=5.0)
# 0-14 THE FLEET AT DAWN: along the carrier's flank, low over the water, up onto the deck and the machines.
shot(0, 7, [C[0] + 160, 14, C[1] + 260], [C[0], 30, C[1] - 60], [C[0] + 120, 22, C[1] + 120], [C[0], 34, C[1] - 120], "the carrier", fov=40)
shot(7, 14, [C[0] - 60, DECK + 6, C[1] + 170], [C[0], DECK + 10, C[1] - 60], [C[0] - 40, DECK + 9, C[1] + 60], [C[0] + 20, DECK + 10, C[1] - 120],
     "the machines on the deck", fov=45)
# 14-22 THE BATTLESHIPS OPEN UP on the bluff.
for i, (bb, x, z) in enumerate([("bb0", -900, 3600), ("bb1", 1000, 3900), ("bb2", -2200, 4200)]):
    for s in range(3):
        ev(14.5 + i * 0.9 + s * 2.4, "fire", **{"from": [x + (30 if x < 0 else -30), 22, z - 40 + s * 30]}, target=[x * 0.2 + s * 150 - 150, 0, -1400 - s * 200],
           dur=0.3, rate=6, spread=80, speed=800, len=70, col="#ffcf80", flash=6.0, boom=40, hit=False)
shot(14, 22, [-1060, 5, 3420], "bb0", [-1010, 7, 3400], "bb0", "the battleships", fov=46)
# 22-35 THE LANDING GOES IN (Kagari, Tsukikage: the flashbacks): the A-6s wading, the landing craft, the shells over.
shot(22, 29, chase("a6_1", [-14, 4, -34]), chase("a6_1", [0, 10, 0]), chase("a6_1", [10, 3, -30]), chase("a6_1", [0, 11, 0]), "the A-6s wading in", fov=46)
shot(29, 35.5, chase("lc1", [-30, 7, -60]), chase("lc1", [0, 3, 0]), chase("lc1", [25, 9, -55]), chase("lc1", [0, 3, 0]), "the landing craft", fov=44)
for s in range(5):
    ev(28.0 + s * 1.6, "fire", **{"from": [-2200 + s * 900, 25, 4100]}, target=[-600 + s * 300, 0, -1700], dur=0.2, rate=5, spread=60,
       speed=850, len=80, col="#ffcf80", flash=4.0, boom=45, hit=False)
# 35-48 THE DECK (Shigure, Ace): close on the machines, Ace's; his jump units light at 47.
shot(35.5, 41, chase("shigure_sea", [-14, 6, -22]), chase("shigure_sea", [0, 10, 0]), chase("shigure_sea", [-10, 8, -18]), chase("shigure_sea", [0, 11, 0]),
     "Shigure's machine", fov=40)
shot(41, 45.5, chase("ace_sea", [9, 12, -16]), chase("ace_sea", [0, 13, 0]), chase("ace_sea", [5, 13, -11]), chase("ace_sea", [0, 13.5, 0]),
     "Ace's machine", fov=36, ease="smooth")
ev(52.6, "boost", actor="ace_sea", dur=1.0)
shot(45.5, 50, [C[0] - 90, DECK + 40, C[1] + 160], [C[0], DECK, C[1] - 20], [C[0] - 70, DECK + 34, C[1] + 120], [C[0], DECK, C[1] - 60], "the flight on the deck", fov=46)
# 50-58 LAUNCH (Kurenai: "Launch."): off the deck one after another, the camera swinging round with them.
shot(50, 54, [C[0] + 70, DECK + 14, C[1] + 40], [C[0], DECK + 8, C[1] - 40], [C[0] + 60, DECK + 20, C[1] - 20], [C[0], DECK + 14, C[1] - 120], "the deck", fov=50)
for gid, *_r in GIRLS:
    a = SEA_RUN[gid]
    ev(a["keys"][1]["t"] - 0.1, "boost", actor=f"{gid}_sea", dur=1.6)
shot(54, 58, chase("ace_sea", [6, 3, 18]), "ace_sea", chase("ace_sea", [-5, 2, 14]), "ace_sea", "off the deck behind Ace", fov=58, shake=0.4)
# 58-70 THE RUN IN: right down on the water, the Laser-class lighting the sky, the beach ahead.
for i, (t, fx, tx) in enumerate([(58.4, -500, -200), (60.1, 600, 300), (61.6, -100, 500), (63.2, 900, -400), (65.0, -800, 100), (66.3, 200, -100)]):
    ev(t, "beam", **{"from": [fx, 0, -1900]}, to=[tx, 220 + i * 40, 1200 + i * 250], dur=1.1, width=2.2)
shot(58, 62, chase("kagari_sea", [-12, 3, -30]), chase("kagari_sea", [0, 8, 0]), chase("kagari_sea", [8, 4, -26]), chase("kagari_sea", [0, 8, 0]),
     "low over the waves", fov=60, shake=0.6)
shot(62, 66, [-60, 4, 820], "ace_sea", [-60, 4, 820], "ace_sea", "they scream past", fov=40)
camera[-2]["look"] = "ace_sea"
camera[-1]["look"] = "ace_sea"
shot(66, 70, chase("ace_sea", [0, 6, 22]), chase("ace_sea", [0, 4, -300]), chase("ace_sea", [3, 7, 20]), chase("ace_sea", [0, 2, -400]),
     "the beach ahead", fov=62, shake=0.8)
ev(66.0, "fx", kind="speedlines", dur=4.0, alpha=0.35, clear=0.3)
# 70-90 THE BEACH (Hayabusa, Kogarashi, Shirasagi): they land in the middle of it and fight.
shot(70, 74, chase("hayabusa", [12, 6, -32]), "hayabusa", chase("hayabusa", [6, 8, -26]), "hayabusa", "landing on the strand", fov=50, shake=0.5)
for gid, t0 in [("hayabusa", 72.5), ("kagari", 73.0), ("tsukikage", 73.5), ("ace", 73.2), ("kogarashi", 74.0), ("shirasagi", 74.5), ("ibuki", 74.2), ("shigure", 74.8)]:
    bx, bz = BEACH[gid]
    for s in range(4):
        ev(t0 + s * 4.1, "fire", actor=gid, target=[bx + (s - 1.5) * 60, 0, -420 + s * 30], dur=2.6, rate=10, spread=30)
    ev(t0 + 0.2, "cull", herd="tide_near", at=[bx, 0, -400], r=35, gore=False)
shot(74, 78.5, chase("kogarashi", [-12, 6, -26]), "kogarashi", chase("kogarashi", [-18, 7, -22]), "kogarashi", "Kogarashi", fov=46, shake=0.3)
ev(74.2, "boost", actor="kogarashi", dur=3.0)
LAND["kogarashi"]["keys"][-1:] = [key(74.2, (300, 0, -300), mode="ground"), key(77.0, (260, 22, -380), mode="jump", face="path"),
                                  key(80.0, (250, 0, -330), mode="ground", face="yaw", yaw=0), key(120.0, (250, 0, -320))]
shot(78.5, 87.5, chase("shirasagi", [10, 12, 18]), [-300, 5, -520], chase("shirasagi", [-8, 12, 18]), [-300, 5, -520], "Shirasagi holds", fov=48)
# 90-108 THE TSAs AND THE COST (Wadatsumi 2, Thunderbolt 1, Ibuki): the A-6s ashore firing, the A-10's rotaries, Ibuki down.
for i in range(4):
    ev(86.0 + i * 0.4, "fire", **{"from": chase(f"a6_{i}", [0, 9, -3])}, target=[-400 + i * 260, 0, -480], dur=8.0, rate=7, spread=40, col="#ffd27a")
shot(87.5, 94, [-560, 4, 30], ["a6_1"], [-540, 5, 10], ["a6_1"], "Wadatsumi 2 holding", fov=40, shake=0.3)
camera[-2]["look"] = "a6_1"
camera[-1]["look"] = "a6_1"
ev(93.8, "fire", **{"from": chase("a10", [-4, 9, -5])}, target=[420, 0, -480], dur=5.0, rate=18, spread=25, col="#ffb070", len=16, flash=0.8, snd="ac36_shot")
ev(93.8, "fire", **{"from": chase("a10", [4, 9, -5])}, target=[440, 0, -470], dur=5.0, rate=18, spread=25, col="#ffb070", len=16, flash=0.8)
ev(95.0, "cull", herd="tide_near", at=[430, 0, -420], r=60)
shot(94, 99, chase("a10", [26, 9, -52]), chase("a10", [0, 13, 0]), chase("a10", [16, 11, -46]), chase("a10", [0, 14, 0]), "the A-10's rotaries", fov=46, shake=0.5)
ev(98.0, "boom", at=[-226, 4, -132], size=14)
shot(99, 107.2, [-206, 3, -112], [-226, 3, -128], [-210, 4, -116], [-226, 3, -128], "Ibuki down", fov=40)
for s in range(3):
    ev(100.6 + s * 1.8, "fire", actor="ibuki", target=[-220, 0, -420], dur=1.0, rate=9, spread=30)
# 108-121 HOPELESS ODDS (Kurenai): the tide from above, and the Fort-class waking, striding down through the shells.
shot(107.2, 113, [0, 160, 200], [0, 0, -500], [0, 170, 120], [0, 0, -560], "the tide", fov=55)
for s in range(8):
    ev(108.5 + s * 1.1, "fire", **{"from": [-2200 + s * 500, 25, 4100]}, target=[-140 + (s % 3 - 1) * 90, 0, -1500 + s * 60], dur=0.2, rate=5,
       spread=70, speed=900, len=80, col="#ffcf80", flash=4.0, boom=40, hit=False)
shot(113, 121.5, [-40, 4, -1250], "fort", [-60, 3, -1180], "fort", "the Fort-class wakes", fov=30, fov1=38)
camera[-2]["look"] = "fort"
camera[-1]["look"] = "fort"
# 121-129 KAGARI, ACE: "Make it matter." "I'm going in."
shot(121.5, 129.5, chase("kagari", [6, 12, -14]), chase("kagari", [0, 12, 0]), chase("kagari", [5, 12, -12]), chase("kagari", [0, 12, 0]), "Kagari", fov=40)
ev(130.9, "boost", actor="ace", dur=1.4)

# --- 129-168 BERSERK (the swell at 2:09): Ace through the tide to the Fort-class, never still -------------------------
# His path: weaving forward through the herds, quick boosts, cuts and bursts; at the Fort ~150; legs 152-158; it dies 160.
ACE_PATH = [  # t, x, h, z, extras
    (129.0, 20, 0, -180, {"mode": "ground"}),
    (130.8, 20, 0, -182, {"mode": "ground"}),
    (131.6, 10, 14, -250, {"mode": "jump", "face": "path"}),
    (132.0, -60, 3, -330, {"mode": "noe", "roll": -25}),
    (134.0, 30, 2, -400, {"mode": "noe", "roll": 30}),
    (136.0, -20, 18, -470, {"mode": "jump", "roll": 0}),
    (138.0, -90, 0, -520, {"mode": "ground"}),
    (139.5, -60, 0, -540, {"mode": "ground"}),
    (141.0, 10, 22, -600, {"mode": "jump", "face": "path"}),
    (143.0, 60, 3, -660, {"mode": "noe", "roll": 35}),
    (145.0, -20, 4, -620, {"mode": "noe", "roll": -40}),
    (147.0, -120, 6, -600, {"mode": "noe", "roll": -20}),
    (149.0, -110, 0, -590, {"mode": "ground", "face": "fort"}),
    (152.0, -130, 2, -585, {"mode": "noe", "face": "fort"}),
    (155.0, -30, 3, -560, {"mode": "noe", "face": "fort"}),
    (158.0, -60, 30, -620, {"mode": "jump", "face": "fort"}),
    (161.0, -40, 45, -660, {"mode": "jump", "face": "fort"}),
    (164.5, -70, 0, -470, {"mode": "ground", "face": "yaw", "yaw": 180}),
    (LENGTH, -70, 0, -468, {"mode": "ground"}),
]
LAND["ace"]["keys"] = LAND["ace"]["keys"][:4] + [key(t, (x, h, z), **ex) for t, x, h, z, ex in ACE_PATH]
for t in [135.6, 140.8, 146.2, 151.6, 157.6]:
    ev(t, "boost", actor="ace", dur=0.7)
# The cuts (sword, right hand) and the bursts (rifle, left), each felling what's round him.
CUTS = [132.4, 133.4, 134.8, 137.9, 139.2, 142.4, 144.2, 146.0, 148.3]
for i, t in enumerate(CUTS):
    ev(t, "slash", actor="ace", var=i % 3)
    ev(t + 0.18, "cull", herd="tide_near" if i < 5 else "tide", at={"actor": "ace", "offset": [0, 0, -12]}, r=26)
    ev(t + 0.18, "cull", herd="grapplers", at={"actor": "ace", "offset": [0, 0, -14]}, r=22, gore=False)
    ev(t + 0.18, "cull", herd="destroyers", at={"actor": "ace", "offset": [0, 0, -14]}, r=20, gore=False)
BURSTS = [(131.9, -40, -360), (132.5, 80, -420), (135.4, -120, -500), (138.5, 40, -620), (141.6, -160, -640), (144.8, 60, -700), (147.4, -200, -660)]
for t, x, z in BURSTS:
    ev(t, "fire", actor="ace", target=[x, 0, z], dur=1.0, rate=14, arms="left", spread=18)
    ev(t + 0.5, "cull", herd="tide", at=[x, 0, z], r=40)
# The Fort-class: three legs off down its left side (152-158), it slumps; rounds into the body; it dies at 160.6.
for i, (t, leg) in enumerate([(152.4, 0), (155.2, 1), (157.4, 2)]):
    ev(t - 0.15, "slash", actor="ace", var=2)
    ev(t, "sever", actor="fort", leg=leg)
    ev(t, "fx", kind="impact", dur=0.25, at=[0.5, 0.5])
ev(158.6, "fire", actor="ace", target="fort", dur=2.0, rate=14, arms="left", spread=4)
ev(160.6, "kill", actor="fort")
ev(160.6, "boom", at={"actor": "fort", "offset": [0, 30, 0]}, size=30)
ev(160.6, "fx", kind="flash", dur=0.4)
for t in [132.4, 137.9, 142.4, 148.3]:
    ev(t, "fx", kind="speedlines", dur=0.5, alpha=0.55, clear=0.25)

# The camera through it: 2-3 s shots, always moving (chases, orbits, low passes), cut on the music's pulses.
B = [
    (129.5, 131.6, chase("ace", [4, 12.5, -12]), chase("ace", [0, 13, 0]), chase("ace", [8, 6, 16]), chase("ace", [0, 8, -40]), 40, 0.2),
    (131.6, 133.6, chase("ace", [-16, 8, -10]), "ace", chase("ace", [-12, 12, 14]), "ace", 52, 0.4),
    (133.6, 135.6, [40, 2, -380], "ace", [30, 3, -420], "ace", 40, 0.2),
    (135.6, 138.0, chase("ace", [0, 30, 30]), chase("ace", [0, 0, -30]), chase("ace", [10, 18, 6]), chase("ace", [0, 0, -40]), 58, 0.5),
    (138.0, 140.8, chase("ace", [14, 7, -16]), "ace", chase("ace", [-14, 7, -14]), "ace", 46, 0.3),
    (140.8, 143.2, [-30, 1.5, -560], "ace", [-10, 2, -600], "ace", 50, 0.3),
    (143.2, 146.0, chase("ace", [-8, 5, 20]), chase("ace", [0, 6, -60]), chase("ace", [8, 4, 16]), chase("ace", [0, 6, -60]), 64, 0.7),
    (146.0, 149.2, [-200, 30, -480], "ace", [-180, 40, -520], "fort", 44, 0.2),
    (149.2, 152.6, chase("ace", [6, 3, 14]), "fort", chase("ace", [-6, 4, 12]), "fort", 56, 0.4),
    (152.6, 155.4, [-210, 5, -540], "ace", [-200, 8, -600], "ace", 48, 0.4),
    (155.4, 158.2, chase("ace", [0, 2, 16]), chase("fort", [0, 20, 0]), chase("ace", [-10, 6, 14]), chase("fort", [0, 25, 0]), 60, 0.6),
    (158.2, 160.6, chase("ace", [8, 4, 10]), chase("fort", [0, 30, 0]), chase("ace", [6, 2, 8]), chase("fort", [0, 26, 0]), 54, 0.5),
    (160.6, 164.5, [40, 6, -380], chase("fort", [0, 20, 0]), [60, 10, -400], chase("fort", [0, 10, 0]), 42, 0.8),
    (164.5, 168.5, chase("ace", [0, 9, -26]), chase("ace", [0, 11, 0]), chase("ace", [0, 11, -38]), chase("ace", [0, 14, 0]), 40, 0.0),
]
for t0, t1, a0, l0, a1, l1, fov, sh in B:
    shot(t0, t1, a0, l0, a1, l1, fov=fov, shake=sh, name="BERSERK")
ev(160.6, "fx", kind="shake", dur=1.5, size=14)
# 2:48 THE END: the Fort down, Ace standing in front of it; black; the title and the fan-game line.
ev(166.5, "fx", kind="fade", dur=LENGTH - 166.5, ramp=2.0)
ev(168.6, "card", text="NDIV\nA free, non-commercial Muv-Luv fan game. Not affiliated with or endorsed by the rights holders.", secs=LENGTH - 168.6)

events.sort(key=lambda e: e["t"])
camera.sort(key=lambda c: c["t"])
data = {
    "title": "BEACHHEAD - TRAILER",
    "about": "The BEACHHEAD trailer (docs/trailer/beachhead_trailer_plan.md), cut to 'Fighting for Those we Love'. Generated by "
             "tools/cutscene/gen_trailer.py: edit there.",
    "zone": "hive_naval", "origin": [0, 8000], "length": LENGTH, "fps": 30, "tod": "overcast", "props": True, "filter": "clean",
    "tracer_width": 1.8,
    "actors": actors, "events": events, "camera": camera,
}
with open(OUT, "w", encoding="utf8", newline="\n") as f:
    json.dump(data, f, ensure_ascii=False, indent=1)
    f.write("\n")
print("wrote", OUT, len(actors), "actors", len(events), "events", len(camera), "camera keys")
