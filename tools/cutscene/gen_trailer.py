"""The BEACHHEAD trailer, round 5 (the Developer 2026-11-07: "completely redo the trailer storyboard"; planned with GPT:
docs/trailer/beachhead_storyboard_r5.md), cut to 'Fighting for Those we Love' with a second swell (0:00-3:30).
(Round 4: git history; round 1: gen_trailer_round1.py.)

  0:00-1:05  THE BEACH COLLAPSES: the line firing into the tide; the three girls die, one after another - Kagari firing
             point-blank into a Destroyer when a second rams her from the side; Hayabusa saving a fallen A-6 from a
             Grappler and crushed by it; Tsukikage's leg cut by a laser, kneeling, firing, her sword out, buried by
             Tank-class. Ace's silent face.
  1:05-1:33  MEMORIES OF THE DEAD: their flashback lines to Ace over their wrecks, the battle a distant rumble.
  1:33-2:09  THE IMPOSSIBLE WALL: the burning line; the battleships' salvo shot out of the sky by dozens of Laser-class;
             Kurenai's "no one comes back alive" over the Fort-class wall and the Heavy Laser-class; Ace: "You can count
             on me", both swords drawn off the pylons.
  2:09-2:49  ACE OPENS THE CORRIDOR: every cut the game's own sword move, per hand (SwordMoves via the cutscene's
             "hand"): chops, rising cuts, pivots, spins, a parry and the counter, the braced NOE pass, a quick-cut chain.
  2:49-3:30  THE BREACH: the battle cry, the second swell; the Heavy Laser-class broken; the wall open, the fleet firing
             through it, the survivors surging; the end card.

Writes data/cutscenes/trailer_beachhead.json and data/cutscenes/trailer/sfx_r5.json (the battle's sounds, the radio barks,
the girls' cries: tools/cutscene/mix_trailer_r5.py mixes them; the movie window records no audio). The lines, faces and
voices from data/cutscenes/trailer/script.json. Every camera is in front of or beside the machines (the Developer: "dont
record from behind the TSF"). Scene-local metres: origin [0, 8000] = the strand (BEACHHEAD's BEACH); +z out to sea, -z
inland toward the Hive (the spire at local z -8000).

    python tools/cutscene/gen_trailer.py
"""
import json
import math
import os
import random

ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", ".."))
SCRIPT = json.load(open(os.path.join(ROOT, "data/cutscenes/trailer/script.json"), encoding="utf8"))
OUT = os.path.join(ROOT, "data/cutscenes/trailer_beachhead.json")
SFX_OUT = os.path.join(ROOT, "data/cutscenes/trailer/sfx_r5.json")
FACES = "res://assets/cutscenes/trailer/faces/"
VO = "res://assets/cutscenes/trailer/vo/"
LENGTH = 210.0
SWELL = 129.0
SWELL2 = 169.3  # (the second swell: the track's phrase at 2:49.3 spliced back to the swell at 2:10.4: mix_trailer_r5.py)
FB = (65.6, 93.0)  # the flashback: the battle a distant rumble

actors, events, camera, SFX = [], [], [], []
_rnd = random.Random(7)


def key(t, at, **kw):
    k = {"t": round(t, 3), "at": [round(v, 2) for v in at]}
    k.update(kw)
    return k


def ev(t, do, **kw):
    e = {"t": round(t, 3), "do": do}
    e.update(kw)
    events.append(e)
    return e


def sfx(t, name, db=0.0, at=None, dur=None, n=None, radio=False):
    """A sound in the offline mix: audio/sfx/<name>_N (a random N of n variants, else <name>), at t; "at" a point (its
    loudness from the camera's distance), "dur" s (looped / cut to it)."""
    SFX.append({"t": round(t, 3), "name": name, "db": db, "at": at, "dur": dur, "n": n, "radio": radio})


def shot(t0, t1, at0, look0, at1=None, look1=None, name="", fov=50.0, fov1=None, shake=0.0, ease="linear"):
    camera.append({"t": round(t0, 3), "name": name, "at": at0, "look": look0, "fov": fov, "cut": True, "shake": shake, "ease": ease})
    camera.append({"t": round(t1 - 0.001, 3), "at": at1 if at1 is not None else at0, "look": look1 if look1 is not None else look0,
                   "fov": fov1 if fov1 is not None else fov, "shake": shake, "ease": ease})


def front(actor, side=0.0, up=8.0, dist=30.0):
    """A point in front of a machine (its heading frame: back < 0 is ahead of it)."""
    return {"actor": actor, "offset": [side, up, -dist]}


def mid(actor, up=9.0):
    return {"actor": actor, "offset": [0, up, 0]}


def fshot(t0, t1, actor, side0, up0, d0, side1, up1, d1, name="", fov=50.0, shake=0.0, look_up=9.0):
    """A frontal shot on one machine, moving from one spot in front of it to another, looking at it."""
    shot(t0, t1, front(actor, side0, up0, d0), mid(actor, look_up), front(actor, side1, up1, d1), mid(actor, look_up), name, fov=fov, shake=shake)


def left_third(cam, subj, k=0.42):
    """A look point that puts subj in the left third of the frame (the flashback portraits fill the right)."""
    dx, dz = subj[0] - cam[0], subj[2] - cam[2]
    d = math.hypot(dx, dz)
    fx, fz = dx / d, dz / d
    return [round(subj[0] - fz * d * k, 1), subj[1], round(subj[2] + fx * d * k, 1)]


# --- The cast -----------------------------------------------------------------------------------------------------

ACE_LIV = {"main": "#5e8f3c", "trim": "#27301f", "accent": "#e8c43a", "pattern": "solid", "decals": {"chest": "frog", "l_shoulder": "number"}}
LIV = {"kagari": {"main": "#8a3036", "trim": "#2a2e38", "accent": "#e6a81c", "pattern": "solid", "decals": {"l_shoulder": "number"}},
       "tsukikage": {"main": "#5d6f9c", "trim": "#1f2430", "accent": "#d8dcf0", "pattern": "split", "decals": {"l_shoulder": "number"}},
       "hayabusa": {"main": "#3b3c42", "trim": "#18191c", "accent": "#ff9a3c", "pattern": "stripes", "decals": {"l_shoulder": "number"}},
       "ace": ACE_LIV,
       "shirasagi": {"main": "#55307a", "trim": "#1e1a24", "accent": "#d4ad2a", "pattern": "solid", "decals": {"l_shoulder": "number"}},
       "kogarashi": {"main": "#d6d4c7", "trim": "#3a2a22", "accent": "#ff7a3a", "pattern": "splinter", "decals": {"l_shoulder": "number"}},
       "ibuki": {"main": "#b49a6a", "trim": "#4a3c2a", "accent": "#e8b060", "pattern": "digital", "decals": {"l_shoulder": "number"}},
       "shigure": {"main": "#4f8487", "trim": "#1c2a2c", "accent": "#e8e6e0", "pattern": "solid", "decals": {"l_shoulder": "number"}}}
STYLE = {"kagari": "k89", "tsukikage": "k89", "hayabusa": "k89", "ace": "k89", "shirasagi": "v3", "kogarashi": "v3", "ibuki": "v3", "shigure": "v3"}
TWO_HAND = {"shirasagi"}
PINTLES = {"kogarashi", "ace"}
SWORD_ONE = {"hayabusa", "tsukikage"}  # (sword and gun: Hayabusa's cut on the Grappler, Tsukikage's last stand)
NUM = {"kagari": 1, "tsukikage": 2, "hayabusa": 3, "ace": 4, "shirasagi": 5, "kogarashi": 6, "ibuki": 7, "shigure": 8}
LINE = {"kagari": (-120, -240), "tsukikage": (130, -230), "hayabusa": (-30, -260), "ace": (20, -210),
        "shirasagi": (-300, -260), "kogarashi": (290, -250), "ibuki": (-210, -200), "shigure": (-170, -170)}
DIES = {"kagari": 22.6, "hayabusa": 43.0, "tsukikage": 63.6}
TSF = {}
for gid, (x, z) in LINE.items():
    a = {"id": gid, "kind": "tsf", "style": STYLE[gid], "livery": LIV[gid], "number": NUM[gid], "mid": 9,
         "keys": [key(0, (x, 0, z), face="yaw", yaw=0, mode="ground", roll=0, pitch=0, pintles=1 if gid in PINTLES else 0)]}
    if gid in TWO_HAND:
        a["rifle"] = "t87s"
    if gid in PINTLES:
        a["pintle"] = "t87"
    if gid in SWORD_ONE:
        a["sword"] = "one"
    TSF[gid] = a
    actors.append(a)
TSF["ace"]["sword"] = "dual"  # (the Developer: "give Ace 2 swords and 2 pintle mguns"; on the pylons until the draw at 124.6)


def tk(gid, t, x, h, z, **kw):
    kw.setdefault("mode", "ground")
    kw.setdefault("roll", 0)
    kw.setdefault("pitch", 0)
    TSF[gid]["keys"].append(key(t, (x, h, z), **kw))


# The survivors hold, fall back through the wrecks at 51-65, hold again; at the breach (182) they surge inland.
for gid in ("shirasagi", "kogarashi", "ibuki", "shigure"):
    x, z = LINE[gid]
    tk(gid, 1.0, x, 0, z, face="yaw", yaw=0)
    tk(gid, 51.0, x, 0, z, face="yaw", yaw=0)
    tk(gid, 65.0, x, 0, z + 40, face="yaw", yaw=0)
    tk(gid, 182.0, x, 0, z + 40, face="yaw", yaw=0)
    tk(gid, 184.5, x, 8, z - 10, mode="jump", face="yaw", yaw=0)
    tk(gid, LENGTH, x * 0.6, 4, z - 280, mode="jump", face="yaw", yaw=0)

# KAGARI (14-24): her spot, a step forward; firing point-blank into a Destroyer (it dies a few metres short), and the
# second Destroyer rams her from the side at 22.6: carried off, rolled, broken on the sand.
tk("kagari", 1.0, -120, 0, -240, face="yaw", yaw=0)
tk("kagari", 13.0, -120, 0, -240, face="yaw", yaw=0)
tk("kagari", 15.0, -120, 0, -252, face="yaw", yaw=0)
tk("kagari", 22.6, -120, 0, -252, face="yaw", yaw=0)
tk("kagari", 23.0, -132, 5, -248, face="yaw", yaw=-30, roll=55, ease="out")
tk("kagari", 23.6, -148, 3, -242, face="yaw", yaw=-55, roll=95)
tk("kagari", 24.3, -156, 1.4, -240, face="yaw", yaw=-62, roll=100, pitch=6, ease="out")
tk("kagari", LENGTH, -156, 1.4, -240, face="yaw", yaw=-62, roll=100, pitch=6)
actors.append({"id": "d_k1", "kind": "destroyer", "mid": 5,
               "keys": [key(0, (-122, 0, -430), face="yaw", yaw=180, show=0), key(17.6, (-122, 0, -430), show=1),
                        key(21.5, (-121, 0, -282), face="path"), key(22.2, (-121, 0, -272), ease="out")]})
actors.append({"id": "d_k2", "kind": "destroyer", "mid": 5,
               "keys": [key(0, (-30, 0, -340), face="yaw", yaw=135, show=0), key(20.9, (-30, 0, -340), show=1),
                        key(22.6, (-112, 0, -256), face="path", path="line"), key(23.6, (-146, 0, -240), path="line"),
                        key(24.4, (-158, 0, -236), ease="out")]})

# HAYABUSA (29.6-44.5): an A-6 down in front of her, a Grappler leaping onto it; she boosts in, cuts its arm, shoves the A-6
# clear, firing at contact range; it catches her, lifts her, crushes her.
tk("hayabusa", 1.0, -30, 0, -260, face="yaw", yaw=0)
tk("hayabusa", 30.4, -30, 0, -260, face="yaw", yaw=0)
tk("hayabusa", 31.0, -42, 5, -284, mode="jump", face="yaw", yaw=20)
tk("hayabusa", 31.5, -48, 0, -292, face="yaw", yaw=20, ease="out")
tk("hayabusa", 34.2, -49, 0, -294, face="yaw", yaw=15)
tk("hayabusa", 35.2, -54, 0, -298, face="yaw", yaw=10)
tk("hayabusa", 38.4, -54, 0, -298, face="yaw", yaw=10)
tk("hayabusa", 39.2, -55, 4, -301, face="yaw", yaw=10, pitch=-18, ease="out")
tk("hayabusa", 42.6, -55, 6, -303, face="yaw", yaw=6, pitch=-26, roll=8)
tk("hayabusa", 43.1, -55, 5, -303, face="yaw", yaw=4, pitch=-42, roll=22, ease="in")
tk("hayabusa", 44.2, -52, 1.4, -296, face="yaw", yaw=0, pitch=-84, roll=10, ease="out")
tk("hayabusa", LENGTH, -52, 1.4, -296, face="yaw", yaw=0, pitch=-84, roll=10)
actors.append({"id": "a6_f", "kind": "a6", "seabed": False, "mid": 6,
               "keys": [key(0, (-62, 0, -305), face="yaw", yaw=10, anim="lie_back"), key(34.4, (-62, 0, -305)),
                        key(35.6, (-84, 0, -292), ease="out"), key(LENGTH, (-84, 0, -292))]})
actors.append({"id": "g_h", "kind": "grappler", "mid": 6,
               "keys": [key(0, (-66, 0, -400), face="yaw", yaw=180, show=0), key(29.0, (-66, 0, -400), show=1),
                        key(29.9, (-63, 0, -330), face="path"), key(30.3, (-62, 6, -318)), key(30.7, (-61, 2, -310), face="yaw", yaw=170),
                        key(34.6, (-60, 0, -312), face="yaw", yaw=165), key(38.4, (-57, 0, -309), face="yaw", yaw=170),
                        key(43.2, (-56, 0, -310), face="yaw", yaw=170), key(LENGTH, (-56, 0, -310))]})

# TSUKIKAGE (51-64): the rearguard of the fall-back, firing; a laser cuts her leg (55.5), she kneels, empties her rifle into a
# Tank-class rush, the sword out (60.4), and they bury her.
tk("tsukikage", 1.0, 130, 0, -230, face="yaw", yaw=0)
tk("tsukikage", 51.0, 130, 0, -230, face="yaw", yaw=0)
tk("tsukikage", 55.5, 130, 0, -222, face="yaw", yaw=0)
tk("tsukikage", 56.0, 130, -2.6, -221, face="yaw", yaw=-6, pitch=10, roll=-6, ease="out")
tk("tsukikage", LENGTH, 130, -2.6, -221, face="yaw", yaw=-6, pitch=10, roll=-6)

# ACE: on the line (the pintles firing), the draw at 124.6, and the charge: the path below.
T = SWELL
ACE = [
    (1.0, 20, 0, -210, {"mode": "ground", "face": "yaw", "yaw": 0}),
    (51.0, 20, 0, -210, {"mode": "ground", "face": "yaw", "yaw": 0}),
    (65.0, 20, 0, -196, {"mode": "ground", "face": "yaw", "yaw": 0}),
    (T, 20, 0, -196, {"mode": "ground", "face": "yaw", "yaw": 0}),
    (T + 1.2, 10, 16, -300, {"mode": "jump", "face": "path"}),
    (T + 3.5, -40, 6, -620, {"mode": "noe", "roll": -20, "face": "yaw", "yaw": 5}),
    (T + 3.9, -45, 7, -660, {"mode": "jump", "face": "yaw", "yaw": 125}),   # the first spin, in the tide
    (T + 4.3, -50, 8, -700, {"mode": "jump", "face": "yaw", "yaw": 245}),
    (T + 4.7, -55, 7, -740, {"mode": "jump", "face": "yaw", "yaw": 365}),
    (T + 6.0, -62, 6, -980, {"mode": "noe", "roll": 15, "face": "path"}),
    (T + 7.2, -60, 10, -1120, {"mode": "noe"}),                                # the corridor's mouth
    (T + 8.6, -76, 12, None, {"mode": "noe", "roll": -30, "fort": "fort_a"}),  # fort_a: the overhead chop
    (T + 9.2, -60, 9, -1215, {"mode": "jump", "face": "yaw", "yaw": 120}),    # the whirlwind
    (T + 9.6, -60, 9, -1235, {"mode": "jump", "face": "yaw", "yaw": 240}),
    (T + 10.0, -60, 9, -1255, {"mode": "jump", "face": "yaw", "yaw": 360}),
    (T + 10.8, -42, 12, None, {"mode": "noe", "roll": 30, "face": "path", "fort": "fort_b"}),  # fort_b: the rising cut
    (T + 11.7, -60, 8, -1365, {"mode": "noe"}),                                # the pintles down the corridor
    (T + 12.6, -76, 12, None, {"mode": "noe", "roll": -30, "fort": "fort_c"}),  # fort_c: the pivot
    (T + 13.2, -60, 9, -1455, {"mode": "jump", "face": "yaw", "yaw": 120}),   # the 360
    (T + 13.6, -60, 9, -1475, {"mode": "jump", "face": "yaw", "yaw": 240}),
    (T + 14.0, -60, 9, -1495, {"mode": "jump", "face": "yaw", "yaw": 360}),
    (T + 14.9, -46, 12, -1528, {"mode": "jump", "face": "path"}),              # fort_d's stab: parried
    (T + 15.3, -68, 11, -1552, {"mode": "noe", "roll": -25}),                 # the dash off it, the counter
    (T + 16.4, -76, 12, None, {"mode": "noe", "roll": -30, "fort": "fort_e"}),
    (T + 17.4, -42, 13, None, {"mode": "noe", "roll": 30, "fort": "fort_f"}),
    (T + 18.6, -60, 4, -1880, {"mode": "noe", "face": "path"}),
    (T + 20.2, -70, 6, -1950, {"mode": "noe"}),
    (T + 20.8, -72, 30, -1990, {"mode": "jump"}),                               # over the Destroyers' charge
    (T + 21.6, -75, 8, -2030, {"mode": "jump", "pitch": 20}),                   # down on them: both blades
    (T + 22.4, -75, 8, -2070, {"mode": "jump", "face": "yaw", "yaw": 120}),     # a spin
    (T + 22.8, -75, 8, -2085, {"mode": "jump", "face": "yaw", "yaw": 240}),
    (T + 23.2, -75, 8, -2100, {"mode": "jump", "face": "yaw", "yaw": 360}),
    (T + 24.4, -40, 5, -2130, {"mode": "noe", "roll": 25, "face": "path"}),
    (T + 25.4, -100, 5, -2180, {"mode": "noe", "roll": -25}),
    (T + 26.6, -151, 12, None, {"mode": "noe", "roll": -30, "fort": "fort_g"}), # fort_g: the high pivot
    (T + 27.6, -120, 10, -2290, {"mode": "noe"}),
    (T + 28.6, -110, 14, -2300, {"mode": "jump", "face": "yaw", "yaw": 0}),     # hovering, the pintles swept both ways
    (T + 31.0, -105, 14, -2312, {"mode": "jump", "face": "yaw", "yaw": 0}),
    (T + 31.8, -130, 4, -2250, {"mode": "noe", "face": "path"}),               # the NOE pass: both blades braced out
    (T + 33.4, -75, 3, -2350, {"mode": "noe", "roll": 10}),
    (T + 34.2, -80, 0, -2380, {"mode": "ground", "face": "yaw", "yaw": 0}),     # down: the Grappler, the chain
    (T + 38.8, -80, 0, -2381, {"mode": "ground", "face": "yaw", "yaw": 0}),
    (T + 39.6, -78, 10, -2410, {"mode": "jump", "face": "path"}),               # the second swell: carving through
    (T + 40.3, -70, 8, -2450, {"mode": "noe"}),
    (T + 41.2, -60, 8, -2490, {"mode": "jump", "face": "yaw", "yaw": 120}),
    (T + 41.6, -60, 8, -2502, {"mode": "jump", "face": "yaw", "yaw": 240}),
    (T + 42.0, -60, 8, -2514, {"mode": "jump", "face": "yaw", "yaw": 360}),
    (T + 43.0, -60, 26, -2610, {"mode": "jump", "face": "path"}),              # over the Heavy Laser-class
    (T + 44.0, -60, 28, -2690, {"mode": "jump", "pitch": 35}),                 # the air brake
    (T + 45.4, -58, 24, -2700, {"mode": "jump", "face": "yaw", "yaw": 180, "spin": True}),
    (T + 48.2, -58, 22, -2695, {"mode": "jump", "face": "yaw", "yaw": 180}),
    (T + 49.2, -60, 10, -2618, {"mode": "jump", "face": "yaw", "yaw": 180}),   # the cross-cut through hl_2
    (T + 49.8, -60, 9, -2608, {"mode": "jump", "face": "yaw", "yaw": 300}),
    (T + 50.2, -60, 9, -2604, {"mode": "jump", "face": "yaw", "yaw": 420}),
    (T + 50.6, -60, 9, -2600, {"mode": "jump", "face": "yaw", "yaw": 540}),
    (T + 51.8, -45, 5, -2565, {"mode": "jump", "face": "yaw", "yaw": 540}),
    (T + 52.8, -40, 0, -2556, {"mode": "ground", "face": "yaw", "yaw": 540}),  # landed, facing the beach
    (LENGTH, -40, 0, -2556, {"mode": "ground", "face": "yaw", "yaw": 540}),
]
FORTS = {"fort_a": (-115, -1200), "fort_b": (-5, -1320), "fort_c": (-115, -1440), "fort_d": (-5, -1560),
         "fort_e": (-115, -1680), "fort_f": (-5, -1800), "fort_g": (-190, -2240)}
FORT_WALK = 20.0


def fz(fid, t):
    return FORTS[fid][1] + FORT_WALK * t / LENGTH


TSF["ace"]["keys"] = []
for t, x, h, z, ex in ACE:
    ex.setdefault("roll", 0)
    ex.setdefault("pitch", 0)
    f = ex.pop("fort", None)
    TSF["ace"]["keys"].append(key(t, (x, h, z if z is not None else fz(f, t)), **ex))
TSF["ace"]["keys"][0]["pintles"] = 1

OTHERS = [(-700, -200), (-560, -150), (560, -160), (720, -210)]
for i, (x, z) in enumerate(OTHERS):
    actors.append({"id": f"other{i}", "kind": "tsf", "style": "k89", "livery": "IMPERIAL WHITE", "number": 11 + i, "mid": 9,
                   "keys": [key(0, (x, 0, z), face="yaw", yaw=0, mode="ground"), key(LENGTH, (x + 10, 0, z + 10), mode="ground")]})
for i, x in enumerate([-460, -360, 380, 470]):
    actors.append({"id": f"a6_{i}", "kind": "a6", "seabed": True, "mid": 8,
                   "keys": [key(0, (x, 0, 140 + i * 15), face="yaw", yaw=0), key(40, (x, 0, 30 + i * 10)), key(182, (x, 0, 10 + i * 10)),
                            key(LENGTH, (x * 0.8, 0, -160 - i * 10))]})
actors.append({"id": "a10", "kind": "tsf", "style": "a10", "mid": 13,
               "keys": [key(0, (60, 0, -120), face="yaw", yaw=0, mode="ground"), key(LENGTH, (60, 0, -115), mode="ground")]})
FLEET = [(-1000, 1150), (-500, 1200), (0, 1150), (500, 1200), (1000, 1150)]
for i, (x, z) in enumerate(FLEET):
    actors.append({"id": f"bb{i}", "kind": "model", "scene": "res://assets/naval/battleship/battleship.glb", "abs": True, "mid": 18,
                   "keys": [key(0, (x, 0, z), face="yaw", yaw=90), key(LENGTH, (x - 60, 0, z))]})


def turret(i, k, t):
    x, z = FLEET[i]
    return [round(x - 60 * t / LENGTH + (-48 if k else 48), 1), 18, z]


actors += [
    {"id": "tide", "kind": "herd", "beta": "tank", "count": 650, "area": [900, 220], "wander": 8, "attrition": [[2, LENGTH - 6, 0.45]],
     "keys": [key(0, (0, 0, -760), face="yaw", yaw=180), key(LENGTH, (0, 0, -420), face="path")]},
    {"id": "tide_near", "kind": "herd", "beta": "tank", "count": 260, "area": [560, 70], "wander": 5, "attrition": [[2, LENGTH - 6, 0.55]],
     "keys": [key(0, (0, 0, -480), face="yaw", yaw=180), key(LENGTH, (0, 0, -360), face="path")]},
    {"id": "grapplers", "kind": "herd", "beta": "grappler", "count": 60, "area": [560, 120], "attrition": [[10, LENGTH - 6, 0.4]],
     "keys": [key(0, (0, 0, -600), face="yaw", yaw=180), key(LENGTH, (0, 0, -420), face="path")]},
    {"id": "destroyers", "kind": "herd", "beta": "destroyer", "count": 30, "area": [700, 160],
     "keys": [key(0, (0, 0, -1050), face="yaw", yaw=180), key(LENGTH, (0, 0, -800), face="path")]},
    {"id": "guard", "kind": "herd", "beta": "tank", "count": 240, "area": [20, 320], "wander": 3,
     "keys": [key(0, (-60, 0, -1500), face="yaw", yaw=180), key(LENGTH, (-60, 0, -1480))]},
    {"id": "guard_g", "kind": "herd", "beta": "grappler", "count": 24, "area": [16, 300],
     "keys": [key(0, (-60, 0, -1510), face="yaw", yaw=180), key(LENGTH, (-60, 0, -1490))]},
    {"id": "field", "kind": "herd", "beta": "tank", "count": 260, "area": [170, 170], "wander": 6,
     "keys": [key(0, (-90, 0, -2230), face="yaw", yaw=180), key(LENGTH, (-90, 0, -2200))]},
    {"id": "field_g", "kind": "herd", "beta": "grappler", "count": 40, "area": [150, 150],
     "keys": [key(0, (-90, 0, -2250), face="yaw", yaw=180), key(LENGTH, (-90, 0, -2220))]},
    {"id": "guard_hl", "kind": "herd", "beta": "tank", "count": 180, "area": [150, 70], "wander": 4,
     "keys": [key(0, (-60, 0, -2520), face="yaw", yaw=180), key(LENGTH, (-60, 0, -2510))]},
    {"id": "guard_hl_g", "kind": "herd", "beta": "grappler", "count": 30, "area": [140, 60],
     "keys": [key(0, (-60, 0, -2530), face="yaw", yaw=180), key(LENGTH, (-60, 0, -2520))]},
]


def charge(hid, n, start, end, t0, t1, area, gone=None, beta="destroyer"):
    """A charge, flat out from start to end over t0-t1, hidden before t0 and after `gone`."""
    ks = [key(0, (start[0], 0, start[1]), face="yaw", yaw=180, show=0), key(t0, (start[0], 0, start[1]), show=1),
          key(t1, (end[0], 0, end[1]))]
    if gone is not None:
        ks.append(key(gone, (end[0], 0, end[1]), show=0))
    actors.append({"id": hid, "kind": "herd", "beta": beta, "count": n, "area": area, "wander": 1, "keys": ks})


charge("d_wave0", 10, (-60, -820), (-60, -470), 8.6, 16.0, [140, 40], gone=16.3)       # breaking through at Hayabusa's line
charge("d_wave1", 12, (110, -900), (110, -470), 47.5, 56.0, [120, 40], gone=56.5)      # the fall-back
charge("d_wave2", 14, (60, -1150), (60, -800), 104.0, 112.0, [160, 40], gone=112.2)
charge("d_ace", 7, (-70, -2120), (-70, -1980), T + 17.5, T + 21.0, [40, 20], gone=T + 24.0)
charge("tsu_rush", 40, (130, -430), (130, -236), 57.2, 62.8, [40, 30], beta="tank")
actors.append({"id": "tsu_pile", "kind": "herd", "beta": "tank", "count": 30, "area": [14, 14], "wander": 0.5,
               "keys": [key(0, (130, 0, -221), face="yaw", yaw=180, show=0), key(62.6, (130, 0, -221), show=1), key(LENGTH, (130, 0, -221))]})
# The ones on her: up her legs and over her (61.4-63.6), still there in the flashback.
for k in range(12):
    ang = k * 0.52 + 0.3
    sx, sz = 130 + 22 * math.sin(ang), -221 - 22 * math.cos(ang)
    ex, ez = 130 + 2.6 * math.sin(ang * 1.7), -221 - 2.6 * math.cos(ang * 1.7)
    hh = 3.0 + (k % 4) * 2.2
    t0 = 61.2 + (k % 6) * 0.25
    actors.append({"id": f"tsu_t{k}", "kind": "tank", "mid": 1.5,
                   "keys": [key(0, (sx, 0, sz), face="yaw", yaw=180, show=0), key(t0 - 0.05, (sx, 0, sz), show=1),
                            key(t0 + 1.2, (ex, hh, ez), face="path"), key(LENGTH, (ex, hh, ez), face="yaw", yaw=_rnd.uniform(0, 360))]})
for fid, (x, z) in FORTS.items():
    actors.append({"id": fid, "kind": "fort", "mid": 32,
                   "keys": [key(0, (x, 0, z), face="yaw", yaw=180), key(LENGTH, (x, 0, z + FORT_WALK))]})
HLS = {"hl_1": (-130, -2560), "hl_2": (-60, -2600), "hl_3": (20, -2570)}
for hid, (x, z) in HLS.items():
    actors.append({"id": hid, "kind": "heavy_laser", "mid": 12, "keys": [key(0, (x, 0, z), face="yaw", yaw=180), key(LENGTH, (x, 0, z))]})
LASERS = []
for k in range(30):
    side = -1 if k % 2 == 0 else 1
    LASERS.append((round(side * _rnd.uniform(280, 760), 1), round(_rnd.uniform(-1900, -1350), 1)))
LASERS_NEAR = [(470 + dx, -1560 + dz) for dx, dz in [(0, 0), (16, -10), (-14, -14), (30, 8), (8, -28), (-26, 4), (22, -34), (-8, 18)]]
for k, (x, z) in enumerate(LASERS + LASERS_NEAR):
    actors.append({"id": f"laser{k}", "kind": "laser", "mid": 3,
                   "keys": [key(0, (x, 0, z), face="yaw", yaw=180 + _rnd.uniform(-12, 12)), key(LENGTH, (x, 0, z))]})
actors.append({"id": "ace_grap", "kind": "grappler", "mid": 6,
               "keys": [key(0, (-80, 0, -2420), face="yaw", yaw=180, show=0), key(T + 33.0, (-80, 0, -2420), show=1),
                        key(T + 34.3, (-80, 0, -2396), face="yaw", yaw=180), key(LENGTH, (-80, 0, -2396))]})

# --- The lines ------------------------------------------------------------------------------------------------------

ACCENT = {"kagari": "#ff7a7a", "tsukikage": "#9fb4ff", "hayabusa": "#ffad5c", "kurenai": "#c49cff", "ace": "#9ccf4a"}
PLATE = {"kagari": "TAKA 1 - KAGARI", "tsukikage": "TAKA 2 - TSUKIKAGE", "hayabusa": "TAKA 3 - HAYABUSA", "ace": "TAKA 4 - ACE",
         "kurenai": "CAPTAIN KURENAI"}
FRAME = {"kagari_flashback": ([0.5, 0.27], [1.25, 1.32]), "tsukikage_flashback": ([0.5, 0.27], [1.2, 1.28]),
         "hayabusa_flashback": ([0.45, 0.32], [1.15, 1.22]), "ace_flashback": ([0.33, 0.3], [1.2, 1.28])}
vo_len = json.load(open(os.path.join(ROOT, "assets/cutscenes/trailer/vo/lengths.json"), encoding="utf8"))
LINES = sorted(SCRIPT["lines"], key=lambda l: l["t"])
for li, ln in enumerate(LINES):
    who = ln["who"]
    fb = ln.get("style") == "flashback" or ln.get("face") == "flashback"
    secs = vo_len.get(ln["id"], max(2.0, len(ln["en"]) / 15.0)) + 0.7
    if li + 1 < len(LINES):
        secs = min(secs, LINES[li + 1]["t"] - ln["t"] - 0.15)
    mood = ln.get("face", "combat")
    e = ev(ln["t"], "face", secs=round(secs, 2), image=FACES + f"{who}_{mood}.png", who=(who.upper() if fb else PLATE[who]),
           accent=ACCENT[who], text=ln["en"], shake=0 if fb or mood == "calm" else 3)
    e["focus"], e["zoom"] = FRAME.get(f"{who}_{mood}", ([0.5, 0.4], [1.12, 1.2]))
    if fb:
        e["style"] = "flashback"
        e["rect"] = [0.3, 0.05, 0.7, 0.9]
    ev(ln["t"] + 0.2, "voice", voice=VO + ln["id"] + ".ogg", secs=round(secs - 0.4, 2), db=0.0)


def cry(t, who, text, secs):
    """A battle-cry portrait (GPT, faces/<who>_cry.png) with her cry, and the cry in the mix."""
    ev(t, "face", secs=secs, image=FACES + f"{who}_cry.png", who=PLATE[who], accent=ACCENT[who], text=text, shake=5,
       focus=[0.5, 0.36], zoom=[1.0, 1.1])
    sfx(t + 0.15, f"vo:r5_{who}_cry", 2.0)


def death(t, who, cut_at):
    """Her last sound on the radio, cut off hard by the dead carrier at cut_at."""
    sfx(t, f"vo:r5_{who}_death", 1.0, dur=cut_at - t, radio=True)
    sfx(cut_at, "static", -6.0, dur=1.6)


MUSIC = "res://assets/cutscenes/music/fighting_for_those_we_love.mp3"
ev(0.0, "music", file=MUSIC, **{"from": 0.0}, dur=SWELL2 + 0.05, db=-1.0, fade=0.0, fade_out=0.05, duck=2.5)
ev(SWELL2, "music", file=MUSIC, **{"from": 130.41}, dur=LENGTH - SWELL2, db=-1.0, fade=0.03, fade_out=6.0, duck=2.5)
ev(0.0, "fx", kind="bars", dur=LENGTH, size=0.09)
ev(0.0, "fx", kind="fade", dur=2.5, ramp=2.5, out=True)
ev(1.0, "card", text="1998\nTHE HIVE COAST", secs=4.5)

# --- The battle all through: the line's fire, the A-6s, the A-10, the fleet's shells ------------------------------------


def arms(gid):
    return "pintles" if gid in PINTLES else ("right" if gid in TWO_HAND else ("left" if gid in SWORD_ONE else "both"))


BUSY = {"kagari": [(13.5, 23.0)], "hayabusa": [(29.5, 45.0)], "tsukikage": [(51.0, 66.0)], "ace": [(119.0, LENGTH)]}
for gid, (x, z) in LINE.items():
    for s in range(60):
        t = 2.0 + s * 4.3 + NUM[gid] * 0.37
        if t > LENGTH - 6 or t > DIES.get(gid, 999) - 1.0 or any(a - 3.4 < t < b for a, b in BUSY.get(gid, [])):
            continue
        if gid != "ace" and t > 182.0:
            continue
        ev(t, "fire", actor=gid, target=[x + ((s * 37) % 120 - 60), 0, -470 + (s % 4) * 25], dur=3.4, rate=9, spread=24, arms=arms(gid))
for s in range(32):
    t = 1.0 + s * 6.4
    ev(t, "fire", **{"from": [-470 + (s % 4) * 280, 9, 40]}, target=[-420 + (s % 4) * 280, 0, -480], dur=3.0, rate=6, spread=40, col="#ffd27a")
for s in range(22):
    t = 3.0 + s * 9.0
    ev(t, "fire", actor="a10", rotaries=True, target=[60 + (s % 3 - 1) * 120, 0, -520], dur=5.0, rate=20, spread=30, col="#ffb070", len=7, flash=0.5)
for s in range(40):
    t = 2.5 + s * 5.0
    if 96.0 < t < 107.0:
        continue
    tgt = [-500 + (s % 7) * 160, 0, -1000 - (s % 3) * 200]
    if t > 182.0:  # (the breach: through the open corridor, at the Hive)
        tgt = [-60 + (s % 3 - 1) * 40, 0, -3200 - (s % 4) * 300]
    ev(t, "fire", **{"from": turret(s % 5, s % 2, t)}, target=tgt, dur=0.2, rate=5, spread=40, speed=900, len=26, col="#ffcf80", flash=3.0,
       boom=40, hit=False)


def stand(t0, t1, gid, side, up, dist, name, fov=44.0, push=4.0, fire=True):
    x, z = LINE[gid]
    shot(t0, t1, [x + side, up, z - dist], [x, 9, z], [x + side * 0.9, up, z - dist + push], [x, 9, z], name, fov=fov)
    if fire:
        ev(t0 + 0.05, "fire", actor=gid, target=[x + side * 0.3, 0, -470], dur=t1 - t0, rate=9, spread=26, arms=arms(gid))


# --- 0:00-1:05 ACT 1: THE BEACH COLLAPSES -----------------------------------------------------------------------------

shot(0, 4.5, [-60, 4, -150], [-10, 40, -2000], [-50, 4, -165], [-10, 40, -2000], "the beachhead, the Hive behind", fov=40)
sfx(1.2, "cannon_far", -2, n=3)
sfx(2.6, "cannon_far", -4, n=3)
shot(4.5, 9, [-260, 7, -300], [-60, 9, -250], [-200, 7, -306], [0, 9, -248], "the line, side-on", fov=42)
stand(9, 14, "hayabusa", 16, 7, 32, "Hayabusa: more coming over the dunes")
for k, (px, pz) in enumerate([(-80, -560), (-50, -540), (-70, -520), (-40, -500)]):
    ev(12.0 + k * 0.45, "cull", herd="d_wave0", at=[px, 0, pz], r=30, bursts=4)
    ev(12.0 + k * 0.45, "boom", at=[px, 4, pz], size=14)
# KAGARI
shot(14, 18, [-175, 6, -262], [-120, 8, -258], [-170, 6, -268], [-120, 8, -262], "Kagari, side-on, firing", fov=44)
ev(14.0, "fire", actor="kagari", target=[-110, 0, -440], dur=3.8, rate=9, spread=18, arms="both")
fshot(18, 22.4, "kagari", 26, 4, 24, 20, 5, 20, "Kagari, point-blank", fov=50, shake=0.4)
ev(18.1, "fire", actor="kagari", target={"actor": "d_k1", "offset": [0, 4, 0]}, dur=3.4, rate=11, spread=4, arms="both", hit=True)
cry(18.4, "kagari", "Eat this!", 4.0)
ev(21.5, "kill", actor="d_k1")
shot(22.4, 26, [-200, 6, -268], [-125, 7, -250], [-196, 6, -270], [-140, 6, -244], "Kagari rammed", fov=46, shake=0.6)
ev(22.6, "fx", kind="impact", dur=0.2)
ev(22.6, "fx", kind="shake", dur=0.7, size=12)
ev(22.65, "boom", at=[-118, 6, -253], size=10)
ev(23.5, "boom", at=[-146, 3, -241], size=8)
sfx(22.6, "crash_impact", 6, at=[-118, 6, -253], n=1)
sfx(22.62, "crush_metal", 4, at=[-118, 6, -253], n=3)
death(22.0, "kagari", 22.75)
shot(26, 30, [-215, 5, -300], [-150, 4, -240], [-210, 5, -302], [-150, 4, -238], "the Destroyer skids; the A-6s fire past", fov=40)
sfx(26.4, "vo:bark_05", 0, radio=True)
# HAYABUSA
shot(30, 34, [-20, 6, -335], [-58, 4, -306], [-24, 6, -333], [-55, 5, -304], "the Grappler on the A-6; Hayabusa in", fov=48)
ev(30.6, "slam", actor="g_h", side=1)
sfx(30.7, "g_slam_hit", 4, at=[-62, 2, -306], n=3)
sfx(31.0, "vo:bark_14", 0, radio=True)
ev(30.45, "boost", actor="hayabusa", dur=0.7)
ev(31.4, "slash", actor="hayabusa", r=90, hit="g_h")
cry(30.5, "hayabusa", "Get away from it!", 3.5)
shot(34, 38.3, [-22, 6, -306], [-60, 6, -300], [-24, 6, -304], [-62, 6, -299], "Hayabusa shoves the A-6 clear, firing", fov=46)
ev(34.2, "fire", actor="hayabusa", target={"actor": "g_h", "offset": [0, 4, 0]}, dur=4.0, rate=10, spread=3, arms="left", hit=True)
sfx(34.6, "metal_twist", 2, at=[-62, 2, -305], n=2)
shot(38.3, 43, [-28, 8, -322], [-55, 7, -302], [-30, 9, -320], [-55, 8, -302], "caught, lifted", fov=44, shake=0.3)
ev(38.4, "slam", actor="g_h", side=-1)
sfx(38.5, "g_swipe_hit", 4, at=[-55, 6, -301], n=3)
ev(38.7, "fire", actor="hayabusa", target=[-58, 90, -360], dur=4.0, rate=10, spread=30, arms="left")
death(40.2, "hayabusa", 43.2)
sfx(39.5, "metal_grind_loop", -2, at=[-55, 6, -302], dur=3.6)
shot(43, 47, [-30, 8, -290], [-56, 6, -303], [-32, 8, -291], [-56, 5, -303], "crushed", fov=40)
ev(43.1, "fx", kind="impact", dur=0.18)
ev(43.15, "boom", at=[-55, 7, -303], size=6)
sfx(43.1, "crush_metal", 6, at=[-55, 6, -302], n=3)
sfx(36.2, "vo:bark_13", -2, radio=True)
# The laser takes a battleship.
ev(44.0, "charge", actor="hl_2", dur=3.2)
ev(47.2, "hl_fire", actor="hl_2", dur=1.6)
ev(47.2, "beam", **{"from": {"actor": "hl_2", "offset": [0, 20, -2]}}, to={"actor": "bb1", "offset": [0, 20, 0]}, dur=1.6, width=4.0)
ev(47.7, "boom", at={"actor": "bb1", "offset": [0, 18, 0]}, size=40)
shot(47, 51, [300, 30, 400], [-500, 30, 1200], [260, 34, 380], [-500, 25, 1200], "the laser on the fleet", fov=40)
sfx(47.2, "laser_beam_far", 4, n=3)
sfx(47.8, "expl_distant", 6, n=3)
sfx(48.6, "carrier_klaxon", -6, n=1)
sfx(48.4, "vo:bark_12", 0, radio=True)
# TSUKIKAGE
fshot(51, 55.3, "tsukikage", -10, 7, 34, -8, 8, 28, "Tsukikage, the rearguard", fov=44)
sfx(51.4, "vo:bark_06", 0, radio=True)
sfx(53.8, "vo:bark_07", -2, radio=True)
ev(51.1, "fire", actor="tsukikage", target=[140, 0, -460], dur=4.2, rate=9, spread=20, arms="left")
shot(55.3, 58, [185, 4, -214], [130, 5, -222], [182, 4, -215], [130, 4, -222], "the leg", fov=42)
ev(55.45, "beam", **{"from": {"actor": "laser31", "offset": [0, 3.4, 0]}}, to=[133, 3, -222], dur=0.5, fine=True)
ev(55.6, "boom", at=[133, 3, -222], size=5)
ev(55.6, "fx", kind="flash", dur=0.15, alpha=0.4)
sfx(55.45, "laser_crack", 6, at=[133, 3, -222], n=4)
sfx(55.6, "crush_metal", 2, at=[133, 3, -222], n=3)
fshot(58, 61.2, "tsukikage", 8, 5, 26, 6, 5, 22, "kneeling, firing, the sword out", fov=46, shake=0.3, look_up=7)
ev(58.0, "fire", actor="tsukikage", target={"actor": "tsu_rush", "offset": [0, 1, 0]}, dur=2.4, rate=10, spread=10, arms="left", hit=True)
for k in range(5):
    ev(58.3 + k * 0.45, "cull", herd="tsu_rush", at={"actor": "tsu_rush", "offset": [(k % 3 - 1) * 10, 0, -10]}, r=10, bursts=5)
cry(58.2, "tsukikage", "It's not over yet...!", 3.0)
sfx(60.45, "ar_stop", 0, at=[130, 6, -221], n=3)
ev(60.6, "slash", actor="tsukikage", r=60)
ev(61.0, "cull", herd="tsu_rush", at=[130, 0, -232], r=8, bursts=6)
shot(61.2, 64.1, [205, 11, -195], [130, 5, -221], [202, 11, -197], [130, 4, -221], "swallowed", fov=36)
death(61.4, "tsukikage", 63.9)
sfx(61.3, "metal_chomp", 2, at=[130, 4, -221], n=3)
sfx(62.4, "metal_chomp", 0, at=[130, 4, -221], n=3)
# Ace, silent.
ev(64.1, "face", secs=1.5, image=FACES + "ace_combat.png", who=PLATE["ace"], accent=ACCENT["ace"], text="", shake=2, rect=[0.0, 0.0, 1.0, 1.0],
   focus=[0.5, 0.42], zoom=[1.25, 1.3], fade=0.1, fade_out=0.3, feather=0.0)
fshot(64.1, 65.8, "ace", 0, 10, 20, 0, 10, 18, "Ace", fov=36, look_up=11)

# --- 1:05-1:33 ACT 2: MEMORIES OF THE DEAD (their wrecks, left; the memory, right) -------------------------------------

ev(65.6, "fx", kind="flash", dur=0.6, alpha=0.5)
for t0, t1, cam0, cam1, subj, name in [(66, 75, [-196, 5, -214], [-188, 5, -220], [-156, 2, -240], "Kagari's wreck"),
                                       (75, 84, [-92, 6, -270], [-86, 6, -274], [-54, 3, -298], "Hayabusa's wreck"),
                                       (84, 93, [176, 8, -196], [170, 8, -199], [130, 4, -221], "where Tsukikage went down")]:
    shot(t0, t1, cam0, left_third(cam0, subj), cam1, left_third(cam1, subj), name, fov=40)
for t, at in [(66.2, [-152, 3, -240]), (75.3, [-55, 6, -300]), (84.2, [128, 3, -222])]:
    ev(t, "boom", at=at, size=4)

# --- 1:33-2:09 ACT 3: THE IMPOSSIBLE WALL ------------------------------------------------------------------------------

ev(92.9, "fx", kind="flash", dur=0.3)
shot(93, 97, [-255, 5, -175], [-120, 6, -262], [-248, 5, -178], [-110, 6, -262], "the burning line, falling back", fov=42)
ev(93.2, "boom", at=[-84, 3, -292], size=8)
sfx(93.6, "vo:bark_04", 0, radio=True)
sfx(95.6, "rf_scream", -6, n=12, radio=True)
SHOTS_HL = [(95.0, "hl_3", {"actor": "other2", "offset": [0, 10, 0]}, 98.0),
            (103.5, "hl_1", {"actor": "other0", "offset": [0, 10, 0]}, 106.5),
            (107.0, "hl_3", {"actor": "bb0", "offset": [0, 20, 0]}, 110.0),
            (111.0, "hl_2", {"actor": "other3", "offset": [0, 10, 0]}, 114.0),
            (115.0, "hl_1", {"actor": "bb2", "offset": [0, 20, 0]}, 118.0)]
for t0, hid, target, tf in SHOTS_HL:
    ev(t0, "charge", actor=hid, dur=tf - t0)
    ev(tf, "hl_fire", actor=hid, dur=1.6)
    ev(tf, "beam", **{"from": {"actor": hid, "offset": [0, 20, -2]}}, to=target, dur=1.6, width=4.0)
    ev(tf + 0.4, "boom", at=target, size=40 if target["actor"].startswith("bb") else 20)
    sfx(tf, "laser_beam_far", 0, n=3)
    sfx(tf + 0.4, "expl_distant", 2, n=3)
for i, t in [(2, 98.4), (0, 106.9), (3, 114.4)]:
    x, z = OTHERS[i]
    a = next(x_ for x_ in actors if x_["id"] == f"other{i}")
    a["keys"] = [a["keys"][0], key(t, (x + 5, 0, z + 5), mode="ground"), key(t + 0.6, (x + 8, 1.4, z + 14), mode="ground", pitch=80, ease="out"),
                 key(LENGTH, (x + 8, 1.4, z + 14), pitch=80)]
SHELL_V = 900.0
NSHELL = 96
for n in range(NSHELL):
    ti = 99.4 + n * (106.6 - 99.4) / NSHELL + _rnd.uniform(-0.05, 0.05)
    p = [round(_rnd.uniform(-650, 650), 1), round(_rnd.uniform(170, 330), 1), round(_rnd.uniform(-950, -280), 1)]
    shp, tur = n % 5, (n // 5) % 2
    lid = (len(LASERS) + n % len(LASERS_NEAR)) if ti > 103.6 and n % 3 != 2 else _rnd.randrange(len(LASERS))
    lx, lz = (LASERS + LASERS_NEAR)[lid]
    if ti > 103.6 and lid >= len(LASERS):
        p = [round(lx + _rnd.uniform(-160, 160), 1), round(_rnd.uniform(140, 260), 1), round(lz + _rnd.uniform(350, 700), 1)]
    s0 = turret(shp, tur, ti)
    d = sum((a - b) ** 2 for a, b in zip(s0, p)) ** 0.5
    ts = ti - d / SHELL_V
    ev(ts, "fire", **{"from": s0}, target=p, dur=0.05, rate=20, spread=0, speed=SHELL_V, len=30, col="#ffd890", flash=3.2, hit=False)
    ev(ti - 0.3, "beam", **{"from": {"actor": f"laser{lid}", "offset": [0, 3.4, 0]}}, to=p, dur=0.55, fine=True)
    ev(ti, "boom", at=p, size=12)
    if n % 3 == 0:
        sfx(ti - 0.3, "laser_crack", -4, n=4)
    if n % 2 == 0:
        sfx(ti, "shell_blast", -6, n=3)
for k in range(10):
    sfx(97.2 + k * 0.38, "cannon_near" if k < 5 else "cannon_far", 4 - k * 0.5, n=3)
shot(97, 101, [700, 9, 1050], [-900, 30, 1190], [690, 10, 1056], [-900, 34, 1190], "the battleships' salvo", fov=44)
shot(101, 103.8, [-110, 6, -150], [40, 210, -700], [-100, 7, -158], [40, 225, -700], "the shells shot out of the sky", fov=58)
shot(103.8, 106.5, [385, 5, -1610], [470, 22, -1550], [388, 5, -1606], [470, 30, -1540], "the Laser-class firing up", fov=50)
shot(106.5, 112, [120, 4, -800], [-30, 50, -1700], [110, 5, -812], [-30, 56, -1700], "the Fort-class wall, the Destroyers charging", fov=40)
shot(112, 116, [-150, 8, -2380], [-110, 40, -2700], [-140, 9, -2390], [-80, 44, -2700], "the Heavy Laser-class, the spire behind", fov=38)
shot(116, 119, [260, 14, -600], [20, 120, -6000], [250, 15, -620], [20, 130, -6000], "the Fort files and the Hive", fov=26)
sfx(106.8, "d_herd_far_loop", -2, dur=5.0)
# ACE: "Captain. What did I tell you, the first time we met?" ... the draw ... "You can count on me."
fshot(119, 124.5, "ace", 6, 10, 18, 3, 11, 14, "Ace", fov=36, look_up=12)
ev(124.6, "draw", actor="ace")
ev(125.3, "draw", actor="ace", hand="l")
for t in (124.9, 125.6):
    sfx(t, "rs_clamp", 2, n=2)
    sfx(t + 0.5, "sword_clang", -2, n=2)
shot(124.5, 127.2, [52, 12, -206], [20, 12, -197], [50, 11, -204], [20, 12, -197], "the swords off the pylons", fov=40)
fshot(127.2, SWELL, "ace", 6, 5, 28, 3, 5, 24, "you can count on me", fov=48, look_up=11)

# --- 2:09-2:49 ACT 4: ACE OPENS THE CORRIDOR ---------------------------------------------------------------------------


def cut(t, hand, r=0.0, hit=None, ln=None, quick=False):
    """One of Ace's cuts: SwordMoves' slash on that hand ("r": the cut's way, 0 down, 90 across left to right, 180 rising)."""
    e = ev(t, "slash", actor="ace", hand=hand, r=r)
    if hit:
        e["hit"] = hit
    if ln or quick:
        e["len"] = ln or 0.62
    L = ln or (0.62 if quick else 0.95)
    sfx(t + L * 0.35, "sword_swing", 0, at={"actor": "ace", "offset": [0, 8, 0]}, n=3)
    if hit:
        sfx(t + L * 0.42, "sword_cut", 4, at={"actor": "ace", "offset": [0, 8, 0]}, n=2)
    return e


def arc(t, var, ln, both=True):
    """Ace's spin / pivot, the blade(s) out: SwordMoves' arc ("var": +-2 the 360, +-1 the 180 pivot, 3 / 4 high)."""
    ev(t, "arc", actor="ace", var=var, len=ln)
    if both:
        ev(t, "arc", actor="ace", hand="l", var=-var, len=ln)
    sfx(t + 0.1, "whoosh", 2, at={"actor": "ace", "offset": [0, 8, 0]}, n=2)
    sfx(t + ln * 0.4, "sword_swing", 2, at={"actor": "ace", "offset": [0, 8, 0]}, n=3)


ev(T + 0.1, "boost", actor="ace", dur=1.6)
sfx(T + 0.1, "jet_burst", 6, at={"actor": "ace", "offset": [0, 8, 0]}, n=2)
for dt in [3.2, 5.6, 7.0, 8.4, 10.6, 12.4, 14.9, 16.2, 17.2, 18.6, 20.6, 24.2, 26.4, 31.6, 39.6, 40.3, 42.8, 49.0]:
    ev(T + dt, "boost", actor="ace", dur=0.6)
    sfx(T + dt, "jet_burst", 0, at={"actor": "ace", "offset": [0, 8, 0]}, n=2)
for dt, x, z in [(1.0, -20, -560), (2.8, -60, -700), (5.2, -120, -900)]:
    ev(T + dt, "fire", actor="ace", arms="pintles", target=[x, 0, z], dur=1.2, rate=16, spread=18)
    ev(T + dt + 0.5, "cull", herd="tide", at=[x, 0, z], r=40, bursts=10)
for i, (dt, hand, r) in enumerate([(2.5, "r", 70), (3.0, "l", -70), (5.6, "r", 120), (6.1, "l", -120)]):
    cut(T + dt, hand, r, quick=True)
    ev(T + dt + 0.3, "cull", herd="tide" if i else "tide_near", at={"actor": "ace", "offset": [0, 0, -12]}, r=26)
SPINS = [(T + 3.8, -50, -700, ("tide", "tide_near"), 55, 2), (T + 9.1, -60, -1235, ("guard", "guard_g"), 24, 4),
         (T + 13.1, -60, -1475, ("guard", "guard_g"), 24, 2), (T + 22.3, -75, -2085, ("field", "field_g"), 45, 2),
         (T + 41.1, -60, -2502, ("guard_hl", "guard_hl_g"), 45, 2), (T + 49.7, -60, -2604, ("guard_hl", "guard_hl_g"), 40, 4)]
for t0, cx, cz, herds, rr, var in SPINS:
    arc(t0, var, 1.0)
    ev(t0, "fire", actor="ace", arms="pintles", target={"actor": "ace", "offset": [0, -6, -70]}, dur=1.2, rate=36, spread=10)
    for k in range(8):
        ang = k * 0.785
        px, pz = cx + rr * math.sin(ang), cz - rr * math.cos(ang)
        for hd in herds:
            ev(t0 + 0.1 + k * 0.14, "cull", herd=hd, at=[round(px, 1), 0, round(pz, 1)], r=max(rr * 0.55, 18), bursts=6)
    ev(t0, "fx", kind="speedlines", dur=1.3, alpha=0.5, clear=0.3)
CUTS = [("fort_a", T + 8.6, [0, 1, 2], ("r", 0, None)),        # the overhead chop
        ("fort_b", T + 10.8, [4, 5, 6], ("r", 180, None)),     # the rising cut
        ("fort_c", T + 12.6, [0, 1, 2], ("l", "arc", -1)),     # the 180 pivot, the left blade
        ("fort_e", T + 16.4, [0, 1, 2], ("l", -100, None)),    # the left, across
        ("fort_f", T + 17.4, [4, 5, 6], ("r", 100, None)),     # the right, across
        ("fort_g", T + 26.6, [0, 1, 2], ("r", "arc", 3))]      # the high pivot
for k, (fid, tc, legs, (hand, r, var)) in enumerate(CUTS):
    if r == "arc":
        ev(tc - 0.3, "arc", actor="ace", hand=hand, var=var, len=0.7)
        sfx(tc - 0.2, "sword_swing", 2, at={"actor": "ace", "offset": [0, 8, 0]}, n=3)
    else:
        cut(tc - 0.4, hand, r)
    for i, leg in enumerate(legs):
        ev(tc + i * 0.1, "sever", actor=fid, leg=leg)
    sfx(tc, "sword_cut", 6, at={"actor": "ace", "offset": [0, 8, 0]}, n=2)
    sfx(tc + 0.05, "flesh_kill", 4, at={"actor": fid, "offset": [0, 10, 0]}, n=4)
    ev(tc, "fx", kind="impact", dur=0.22)
    ev(tc, "fx", kind="shake", dur=0.5, size=8)
    ev(tc + 1.3, "kill", actor=fid)
    sfx(tc + 1.6, "ground_hit", 8, at={"actor": fid, "offset": [0, 0, 0]}, n=3)
    sfx(tc + 1.65, "expl_distant", -2, n=3)
    hd = "field" if fid == "fort_g" else "guard"
    ev(tc + 0.1, "cull", herd=hd, at={"actor": "ace", "offset": [0, 0, -10]}, r=22)
ev(T + 11.6, "fire", actor="ace", arms="pintles", target={"actor": "ace", "offset": [0, -8, -60]}, dur=1.0, rate=30, spread=12)
for k, zz in enumerate([-1380, -1400, -1420]):
    ev(T + 11.8 + k * 0.25, "cull", herd="guard", at=[-60, 0, zz], r=22, bursts=8)
ev(T + 14.6, "parry", actor="ace")
ev(T + 14.6, "parry", actor="ace", hand="l")
ev(T + 15.0, "stab", actor="fort_d", at=[-46, 12, -1528], dur=0.7)
sfx(T + 15.0, "sword_clang", 8, at={"actor": "ace", "offset": [0, 8, 0]}, n=2)
sfx(T + 15.02, "spark_burst", 4, at={"actor": "ace", "offset": [0, 8, 0]}, n=3)
ev(T + 15.05, "fx", kind="flash", dur=0.12, alpha=0.5)
cut(T + 15.2, "r", 90, quick=True)
ev(T + 15.1, "fx", kind="speedlines", dur=0.5, alpha=0.6, clear=0.3)
cut(T + 21.0, "r", 0, ln=0.8)
cut(T + 21.05, "l", 0, ln=0.8)
ev(T + 21.5, "cull", herd="d_ace", at=[-70, 0, -1966], r=60, bursts=7)
for dx in (-18, 0, 18):
    ev(T + 21.55, "boom", at=[-70 + dx, 6, -1966], size=16)
ev(T + 21.5, "fx", kind="impact", dur=0.25)
for k, (dt, hand, r) in enumerate([(24.4, "r", 60), (25.4, "l", -60)]):
    cut(T + dt, hand, r, quick=True)
    ev(T + dt + 0.3, "cull", herd="field", at={"actor": "ace", "offset": [0, 0, -10]}, r=28)
    ev(T + dt + 0.3, "cull", herd="field_g", at={"actor": "ace", "offset": [0, 0, -12]}, r=24)
ev(T + 28.4, "guard", actor="ace")
ev(T + 28.4, "guard", actor="ace", hand="l")
for dt, off, pt in [(28.8, [-50, -14, -50], (-160, -2350)), (30.0, [50, -14, -50], (-60, -2360))]:
    ev(T + dt, "fire", actor="ace", arms="pintles", target={"actor": "ace", "offset": off}, dur=1.3, rate=30, spread=14)
    for k in range(3):
        ev(T + dt + 0.3 + k * 0.3, "cull", herd="field", at=[pt[0] + (k - 1) * 20, 0, pt[1]], r=26, bursts=8)
        ev(T + dt + 0.3 + k * 0.3, "cull", herd="field_g", at=[pt[0] + (k - 1) * 20, 0, pt[1]], r=26, bursts=4)
ev(T + 31.2, "slash", actor="ace", r=0, len=0.01)  # (out of the guard: back to the hands' rest, braced in NOE)
ev(T + 31.2, "slash", actor="ace", hand="l", r=0, len=0.01)
for k in range(7):
    ev(T + 32.0 + k * 0.2, "cull", herd="field", at={"actor": "ace", "offset": [(k % 2 * 2 - 1) * 8, 0, 0]}, r=10, bursts=5)
    sfx(T + 32.0 + k * 0.2, "flesh_hit", -2, at={"actor": "ace", "offset": [0, 3, 0]}, n=8)
ev(T + 34.5, "parry", actor="ace", hand="l")
ev(T + 34.75, "swipe", actor="ace_grap", side=1)
sfx(T + 34.9, "sword_clang", 6, at={"actor": "ace", "offset": [0, 8, 0]}, n=2)
cut(T + 35.0, "r", 90, hit="ace_grap", quick=True)
cut(T + 35.55, "r", 135, hit="ace_grap", quick=True)
cut(T + 35.9, "l", -45, hit="ace_grap", quick=True)
ev(T + 36.3, "kill", actor="ace_grap")
sfx(T + 36.3, "beta_death", 4, at={"actor": "ace", "offset": [0, 4, -8]}, n=3)
for k, (dt, hand, r) in enumerate([(36.6, "r", 45), (37.0, "l", -135), (37.4, "r", 180)]):
    cut(T + dt, hand, r, quick=True)
    ev(T + dt + 0.3, "cull", herd="field", at={"actor": "ace", "offset": [(k % 2 * 2 - 1) * 6, 0, -10]}, r=18)
    ev(T + dt + 0.3, "cull", herd="field_g", at={"actor": "ace", "offset": [(k % 2 * 2 - 1) * 6, 0, -12]}, r=18)
cut(T + 37.8, "r", 0, ln=1.15)
ev(T + 38.4, "cull", herd="field_g", at={"actor": "ace", "offset": [0, 0, -12]}, r=16, bursts=8)

# --- 2:49- ACT 5: THE BREACH -------------------------------------------------------------------------------------------
ev(SWELL2, "fx", kind="flash", dur=0.35, alpha=0.6)
ev(SWELL2, "fx", kind="speedlines", dur=1.2, alpha=0.6, clear=0.3)
for k, (dt, hand, r) in enumerate([(39.8, "r", 70), (40.2, "l", -70), (40.6, "r", 135), (42.4, "l", -135), (42.7, "r", 45)]):
    cut(T + dt, hand, r, quick=True)
    ev(T + dt + 0.3, "cull", herd="guard_hl", at={"actor": "ace", "offset": [0, 0, -10]}, r=24)
    ev(T + dt + 0.3, "cull", herd="guard_hl_g", at={"actor": "ace", "offset": [0, 0, -10]}, r=20)
for dt, hid in [(46.6, "hl_1"), (47.8, "hl_3")]:
    ev(T + dt, "fire", actor="ace", arms="pintles", target=mid(hid, 14), dur=0.2, rate=10, speed=1100, len=18, flash=2.0, boom=14, col="#ffe0a0")
    sfx(T + dt, "ac120", 6, at={"actor": "ace", "offset": [0, 10, 0]}, n=2)
    ev(T + dt + 0.25, "kill", actor=hid)
    sfx(T + dt + 0.3, "expl_distant", 6, n=3)
    sfx(T + dt + 0.3, "flesh_kill", 6, at=mid(hid, 10), n=4)
    ev(T + dt + 0.25, "fx", kind="flash", dur=0.2, alpha=0.6)
    ev(T + dt + 0.25, "fx", kind="shake", dur=0.6, size=10)
ev(T + 44.6, "fx", kind="speedlines", dur=1.0, alpha=0.35, clear=0.35)
cut(T + 48.7, "r", 180, hit="hl_2", ln=0.9)
cut(T + 48.72, "l", 180, ln=0.9)
ev(T + 49.2, "kill", actor="hl_2")
ev(T + 49.2, "fx", kind="impact", dur=0.25)
sfx(T + 49.3, "flesh_kill", 8, at=mid("hl_2", 10), n=4)
for dt, x, z in [(54.6, 40, -2480), (57.8, -150, -2470), (60.2, -40, -2440), (63.0, 60, -2500), (66.0, -120, -2520)]:
    ev(T + dt, "fire", actor="ace", arms="pintles", target=[x, 0, z], dur=1.6, rate=18, spread=20)
    ev(T + dt + 0.6, "cull", herd="guard_hl", at=[x, 0, z], r=40)
    ev(T + dt + 0.6, "cull", herd="guard_hl_g", at=[x, 0, z], r=40)
sfx(182.2, "vo:bark_08", 2, radio=True)
sfx(188.6, "vo:bark_09", 0, radio=True)
sfx(192.4, "vo:bark_10", 0, radio=True)
sfx(195.4, "vo:bark_07", -2, radio=True)

B = [
    (T, T + 2.4, front("ace", 4, 4, 20), mid("ace", 9), front("ace", -6, 8, 26), mid("ace", 9), 60),
    (T + 2.4, T + 3.6, front("ace", -14, 3, 30), mid("ace", 8), front("ace", 12, 6, 32), mid("ace", 8), 62),
    (T + 3.6, T + 5.0, [-10, 9, -680], mid("ace", 8), [-14, 10, -690], mid("ace", 8), 50),
    (T + 5.0, T + 7.2, front("ace", 10, 3, 24), mid("ace", 9), front("ace", 6, 4, 20), mid("ace", 9), 56),
    (T + 7.2, T + 9.0, [-30, 8, -1150], mid("ace"), [-28, 10, -1158], mid("fort_a", 26), 52),
    (T + 9.0, T + 10.4, [-38, 12, -1195], mid("ace", 8), [-36, 13, -1200], mid("ace", 8), 50),
    (T + 10.4, T + 12.2, front("ace", -12, 4, 30), mid("ace", 9), front("ace", -8, 6, 26), mid("ace", 9), 54),
    (T + 12.2, T + 13.1, [-45, 6, -1395], mid("ace"), [-45, 7, -1400], mid("fort_c", 26), 50),
    (T + 13.1, T + 14.4, [-30, 30, -1440], mid("ace", 8), [-32, 31, -1446], mid("ace", 8), 50),
    (T + 14.4, T + 15.8, [-62, 9, -1600], mid("ace"), [-62, 10, -1602], mid("ace"), 44),
    (T + 15.8, T + 17.8, front("ace", 8, 3, 30), mid("ace", 9), front("ace", 4, 5, 26), mid("ace", 9), 56),
    (T + 17.8, T + 20.4, [-20, 5, -1990], mid("ace"), [-22, 6, -1996], mid("ace"), 52),
    (T + 20.4, T + 22.2, [-130, 6, -1960], mid("ace"), [-128, 7, -1968], mid("ace"), 50),
    (T + 22.2, T + 23.6, [-40, 14, -2060], mid("ace", 8), [-42, 15, -2066], mid("ace", 8), 50),
    (T + 23.6, T + 26.0, front("ace", 10, 3, 30), mid("ace", 9), front("ace", -10, 4, 28), mid("ace", 9), 56),
    (T + 26.0, T + 28.0, [-120, 8, -2200], mid("ace"), [-122, 10, -2206], mid("fort_g", 26), 52),
    (T + 28.0, T + 31.6, front("ace", 14, 6, 34), mid("ace", 9), front("ace", 8, 8, 28), mid("ace", 9), 48),
    (T + 31.6, T + 34.2, [-20, 16, -2290], mid("ace", 5), [-18, 15, -2310], mid("ace", 5), 50),
    (T + 34.2, T + 36.4, [-55, 6, -2392], mid("ace", 8), [-56, 6, -2390], mid("ace", 8), 46),
    (T + 36.4, T + 38.4, [-50, 7, -2370], mid("ace", 9), [-52, 7, -2368], mid("ace", 9), 50),
    (T + 38.4, SWELL2, front("ace", 2, 11, 34), mid("ace", 11), front("ace", 1, 11, 30), mid("ace", 11), 44),
    (SWELL2, T + 41.2, front("ace", -6, 4, 24), mid("ace", 9), front("ace", 6, 6, 30), mid("ace", 9), 62),
    (T + 41.2, T + 42.4, [-30, 14, -2470], mid("ace", 8), [-32, 15, -2476], mid("ace", 8), 52),
    (T + 42.4, T + 44.0, [-150, 10, -2580], mid("ace"), [-148, 12, -2590], mid("ace"), 50),
    (T + 44.0, T + 45.6, [10, 22, -2660], mid("ace"), [8, 23, -2664], mid("ace"), 50),
    (T + 45.6, T + 47.1, [45, 24, -2515], mid("ace"), [43, 25, -2520], mid("ace"), 44),
    (T + 47.1, T + 48.4, [60, 10, -2540], mid("hl_3", 12), [58, 11, -2544], mid("hl_3", 12), 46),
    (T + 48.4, T + 49.6, [-20, 8, -2600], mid("ace"), [-22, 9, -2602], mid("ace"), 50),
    (T + 49.6, T + 51.2, [-110, 10, -2600], mid("ace"), [-108, 11, -2604], mid("ace"), 50),
    (T + 51.2, T + 53.0, front("ace", 6, 8, 30), mid("ace", 9), front("ace", 0, 9, 26), mid("ace", 9), 50),
]
for t0, t1, a0, l0, a1, l1, fov in B:
    shot(t0, t1, a0, l0, a1, l1, fov=fov, name="ACE")
shot(T + 53.0, T + 58.0, [-50, 14, -2470], [-60, 60, -6000], [-50, 18, -2490], [-60, 70, -6000], "the wall open, the Hive", fov=30)
shot(T + 58.0, T + 63.0, [-22, 30, -2502], [-40, 12, -2556], [-24, 32, -2500], [-40, 14, -2560], "the shells over him", fov=48)
shot(T + 63.0, T + 68.0, [-150, 26, -470], [-200, 8, -290], [-155, 26, -476], [-205, 8, -320], "the survivors through the breach", fov=44)
fshot(T + 68.0, T + 72.0, "ace", 0, 10, 22, 0, 10, 18, "Ace", fov=38, look_up=11)
ev(T + 68.4, "face", secs=3.2, image=FACES + "ace_combat.png", who=PLATE["ace"], accent=ACCENT["ace"], text="", shake=1)
shot(T + 72.0, LENGTH, front("ace", 0, 10, 40), mid("ace", 10), front("ace", 0, 40, 95), mid("ace", 10), "the end", fov=42)
for k in range(8):
    sfx(T + 53.2 + k * 0.6, "cannon_far", 2 - k * 0.4, n=3)
END = LENGTH - 5.5
ev(END, "fx", kind="fade", dur=LENGTH - END, ramp=2.0)
ev(END + 2.0, "card", text="NDIV\nA free, non-commercial Muv-Luv fan game. Not affiliated with or endorsed by the rights holders.", secs=LENGTH - END - 2.0)

# --- Radio barks in the gaps (anonymous; the cast's own lines carry the story) ----------------------------------------
for t, b in [(2.4, "01"), (6.6, "02"), (11.6, "03"), (99.0, "12"), (112.6, "06"), (137.6, "03"), (150.4, "11"), (158.2, "01")]:
    sfx(t, f"vo:bark_{b}", -2, radio=True)
for t in [16.8, 45.2, 53.0, 102.4, 115.0, 133.6, 146.0, 163.4]:
    sfx(t, "rf_scream", -10, n=12, radio=True)

events.sort(key=lambda e: e["t"])
camera.sort(key=lambda c: c["t"])

# --- The battle's sounds from the events (the offline mix: tools/cutscene/mix_trailer_r5.py) --------------------------
for e in events:
    d, t = e["do"], e["t"]
    if d == "fire":
        src = e.get("actor") or e.get("from")
        if e.get("speed") and e.get("dur", 1) < 0.3:  # (a shell or the 120 mm)
            if isinstance(e.get("from"), list) and e["from"][2] > 900:
                sfx(t, "cannon_far", -6, n=3)
            continue
        a = e.get("arms", "")
        if e.get("rotaries"):
            sfx(t, "ac36_shot", -4, at="a10", dur=e["dur"], n=6)
        elif a.startswith("pintle"):
            sfx(t, "ac36_shot", 0, at=src, dur=e["dur"], n=6)
        else:
            sfx(t, "ar_shot", -2, at=src, dur=e["dur"], n=6)
    elif d == "boom":
        sz = e.get("size", 10)
        sfx(t, "shell_blast" if sz < 30 else "expl_distant", min(sz / 4.0, 8) - 4, at=e["at"], n=3)
    elif d == "kill" and not e["actor"].startswith(("hl_", "fort")):
        sfx(t, "beta_death", 0, at=e["actor"], n=3)
    elif d == "cull" and e.get("bursts", 0) >= 6:
        sfx(t, "flesh_hit", -6, at=e["at"], n=8)

data = {
    "title": "BEACHHEAD - TRAILER",
    "about": "The BEACHHEAD trailer, round 5 (the Developer 2026-11-07), cut to 'Fighting for Those we Love' with a second "
             "swell. Generated by tools/cutscene/gen_trailer.py: edit there.",
    "zone": "hive_naval", "origin": [0, 8000], "length": LENGTH, "fps": 30, "tod": "overcast", "props": True, "filter": "clean",
    "tracer_width": 0.45,
    "actors": actors, "events": events, "camera": camera,
}
with open(OUT, "w", encoding="utf8", newline="\n") as f:
    json.dump(data, f, ensure_ascii=False, indent=1)
    f.write("\n")
with open(SFX_OUT, "w", encoding="utf8", newline="\n") as f:
    json.dump({"_doc": "The trailer's battle sounds for the offline mix (gen_trailer.py writes it; mix_trailer_r5.py reads it). "
               "name: audio/sfx/<name>[_N], or vo:<id> (assets/cutscenes/trailer/vo/<id>.ogg, barks/ for bark_*).",
               "fb": FB, "sfx": sorted(SFX, key=lambda s: s["t"])}, f, ensure_ascii=False, indent=0)
    f.write("\n")
print("wrote", OUT, len(actors), "actors", len(events), "events", len(camera), "camera keys;", len(SFX), "sounds")
