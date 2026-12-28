"""The BEACHHEAD trailer's stills (round 3, the Developer 2026-11-07: "try an alternate method ... use single frame shots
from the game and recreate the scene ... with more VN style static shots"; "lots of close shots of TSFs firing, close
shots of Beta being shot up, etc, cockpit shots of the pilots as they fight").

Each shot is a tiny cutscene of its own (data/cutscenes/trailer_stills/<id>.json): its machines and BETA posed, the
action in its last second played live (--cs-live) so the muzzle flashes, tracers, blood and smoke are in the frame,
one frame grabbed at STILL_T. tools/cutscene/render_trailer_stills.sh renders them all to
assets/cutscenes/trailer/stills/<id>.png; tools/cutscene/gen_trailer.py cuts them to the music.

    python tools/cutscene/gen_trailer_stills.py [shot ...]
"""
import json
import os
import sys

ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "data/cutscenes/trailer_stills")
LEN = 3.0
STILL_T = 2.6  # the frame grabbed (rendered live from 1.0)

ACE_LIV = {"main": "#5e8f3c", "trim": "#27301f", "accent": "#e8c43a", "pattern": "solid", "decals": {"chest": "frog", "l_shoulder": "number"}}
LIV = {"kagari": ("KAGEROU SLATE", 1), "tsukikage": ("KAGEROU SLATE", 2), "hayabusa": ("KAGEROU SLATE", 3), "ace": (ACE_LIV, 4),
       "shirasagi": ("IMPERIAL WHITE", 5), "kogarashi": ("IMPERIAL WHITE", 6), "ibuki": ("IMPERIAL WHITE", 7), "shigure": ("IMPERIAL WHITE", 8)}


def still(at, **kw):
    """Two keys holding a pose for the shot (a little drift so the springs settle)."""
    k0 = {"t": 0, "at": at, "face": kw.pop("face", "yaw"), "yaw": kw.pop("yaw", 0)}
    k0.update(kw)
    drift = kw.pop("drift", [0, 0, 0]) if "drift" in kw else [0, 0, 0]
    k1 = {"t": LEN, "at": [at[0] + drift[0], at[1] + drift[1], at[2] + drift[2]]}
    return [k0, k1]


def tsf(who, at, yaw=0, mode="ground", sword=None, **kw):
    liv, num = LIV[who]
    a = {"id": who, "kind": "tsf", "style": "k89", "livery": liv, "number": num, "mid": 9,
         "keys": still(at, yaw=yaw, mode=mode, **kw)}
    if sword:
        a["sword"] = sword
    return a


def herd(hid, beta, count, at, area, yaw=180, wander=4, **kw):
    a = {"id": hid, "kind": "herd", "beta": beta, "count": count, "area": area, "wander": wander,
         "keys": [{"t": 0, "at": at, "face": "yaw", "yaw": yaw}, {"t": LEN, "at": [at[0], at[1], at[2] + 6]}]}
    a.update(kw)
    return a


def one(bid, kind, at, yaw=180, **kw):
    a = {"id": bid, "kind": kind, "mid": kw.pop("mid", 3), "keys": still(at, yaw=yaw, **kw)}
    return a


def fire(actor, target, t=1.2, dur=1.4, rate=14, spread=6, **kw):
    e = {"t": t, "do": "fire", "actor": actor, "target": target, "dur": dur, "rate": rate, "spread": spread}
    e.update(kw)
    return e


def cam(at, look, fov=40, roll=0):
    return [{"t": 0, "at": at, "look": look, "fov": fov, "roll": roll}, {"t": LEN, "at": at, "look": look, "fov": fov, "roll": roll}]


SHOTS = {}


def shot(sid, actors, events, camera, about=""):
    SHOTS[sid] = {"actors": actors, "events": events, "camera": camera, "about": about}


# --- THE FIGHT ON THE BEACH ---------------------------------------------------------------------------------------
TIDE = lambda n=260, z=-470: herd("tide", "tank", n, [0, 0, z], [260, 90])
shot("beach_wide", [tsf("kagari", [-60, 0, -200]), tsf("hayabusa", [0, 0, -190]), tsf("tsukikage", [60, 0, -205]),
                    tsf("shirasagi", [-130, 0, -215]), tsf("ibuki", [120, 0, -195]), TIDE(320, -460),
                    herd("grap", "grappler", 18, [0, 0, -560], [240, 60])],
     [fire(w, [x, 0, -440], spread=30) for w, x in [("kagari", -60), ("hayabusa", 0), ("tsukikage", 60), ("shirasagi", -130), ("ibuki", 120)]]
     + [{"t": 1.0, "do": "boom", "at": [-40, 0, -470], "size": 22}, {"t": 1.8, "do": "boom", "at": [70, 0, -520], "size": 18}],
     cam([150, 7, -120], [-40, 12, -330], fov=48), "the line on the strand, the tide coming")
shot("fire_kagari", [tsf("kagari", [0, 0, 0]), TIDE(200, -260)],
     [fire("kagari", [0, 10, -250], dur=1.6, spread=20)],
     cam([-14, 7, -16], [0, 11, 0], fov=44), "close on Kagari's machine firing, the rifles at the lens")
shot("fire_hayabusa", [tsf("hayabusa", [0, 0, 0], yaw=10), TIDE(220, -240)],
     [fire("hayabusa", [-20, 0, -230], dur=1.6, rate=16, spread=25)],
     cam([13, 5, -15], [0, 11, 0], fov=46), "low front quarter, Hayabusa firing both rifles")
shot("fire_kogarashi", [tsf("kogarashi", [0, 18, 0], mode="jump", pitch=-8), TIDE(200, -200)],
     [fire("kogarashi", [0, 0, -180], dur=1.6, spread=20), {"t": 1.0, "do": "boost", "actor": "kogarashi", "dur": 1.8}],
     cam([-16, 14, -18], [0, 27, 0], fov=46), "Kogarashi in the air, firing down, jets flaring")
shot("fire_shirasagi", [tsf("shirasagi", [0, 0, 0], yaw=-15), TIDE(160, -220), herd("grap", "grappler", 8, [0, 0, -260], [120, 40])],
     [fire("shirasagi", [20, 0, -230], dur=1.6, spread=12)],
     cam([9, 9, -10], [-2, 10, 0], fov=44), "Shirasagi, side close, firing steady")
shot("fire_pair", [tsf("ibuki", [-8, 0, 0], yaw=25), tsf("shigure", [8, 0, 2], yaw=-25), TIDE(220, -230)],
     [fire("ibuki", [-80, 0, -220], spread=25), fire("shigure", [80, 0, -220], spread=25, t=1.3)],
     cam([-18, 5, -24], [0, 10, 0], fov=48), "Ibuki and Shigure back to back, firing out either way")
shot("tank_face", [one("t1", "tank", [0, 0, 0], yaw=180, gait="walk"), herd("tide", "tank", 60, [0, 0, -40], [80, 30])],
     [], cam([1.5, 2.2, 7], [0, 2.4, 0], fov=34), "a Tank-class's face filling the frame, crawling at us")
shot("tanks_shot", [tsf("hayabusa", [0, 0, 160]), one("t1", "tank", [0, 0, 0]), one("t2", "tank", [8, 0, -6]), one("t3", "tank", [-7, 0, -4]),
                    herd("tide", "tank", 80, [0, 0, -30], [70, 25])],
     [fire("hayabusa", [0, 1, 0], t=0.6, dur=2.0, rate=16, spread=7), {"t": 1.9, "do": "kill", "actor": "t1"}, {"t": 2.2, "do": "kill", "actor": "t3"}],
     cam([14, 4, 14], [0, 1.5, -2], fov=40), "close on Tank-class being shot apart")
shot("grappler_shot", [tsf("tsukikage", [0, 0, 140]), one("g1", "grappler", [0, 0, 0], mid=6), herd("tide", "tank", 60, [0, 0, -40], [60, 25])],
     [fire("tsukikage", "g1", t=0.8, dur=1.8, rate=14, spread=3), {"t": 1.2, "do": "slam", "actor": "g1", "miss": True}],
     cam([-20, 5, 22], [0, 7, 0], fov=42), "a Grappler-class rearing as the rounds hit it")
shot("destroyer", [one("d1", "destroyer", [0, 0, 0], mid=5, gait="run"), herd("tide", "tank", 90, [0, 0, -40], [90, 30])],
     [], cam([-10, 4, 34], [0, 5, 0], fov=40), "a Destroyer-class charging at the lens")
shot("a6_fire", [{"id": "a6", "kind": "a6", "seabed": True, "mid": 8, "keys": still([0, 0, 120], yaw=0)}, TIDE(200, -150)],
     [fire("a6", [0, 0, -140], **{"from": {"actor": "a6", "offset": [0, 9, -3]}}, dur=2.0, rate=8, spread=30, col="#ffd27a")],
     cam([-14, 3, 96], [0, 9, 120], fov=44), "an A-6 in the surf firing up the beach")
shot("a10_fire", [{"id": "a10", "kind": "tsf", "style": "a10", "mid": 12, "keys": still([0, 0, 0], yaw=0, mode="ground")}, TIDE(260, -260)],
     [fire("a10", [0, 0, -240], rotaries=True, t=0.2, dur=2.6, rate=30, spread=30, col="#ffb070", len=16, flash=0.8)],
     cam([-18, 6, -22], [-2, 13, 0], fov=46), "the A-10's rotaries roaring, front quarter (its left: the right-hand rotary's pauldron rides up with the arm)")
shot("ships_fire", [{"id": "bb", "kind": "model", "scene": "res://assets/naval/battleship/battleship.glb", "abs": True, "mid": 20,
                     "keys": still([0, 0, 0], yaw=90)}],
     [{"t": 2.2 + i * 0.12, "do": "fire", "from": [30 - i * 20, 22, -6], "target": [-200, 0, -3000], "dur": 0.1, "rate": 5, "spread": 5,
       "speed": 300, "len": 40, "col": "#ffcf80", "flash": 9.0, "hit": False} for i in range(3)],
     cam([-60, 6, -130], [0, 18, 0], fov=46), "a battleship's broadside")
shot("jump_fire", [tsf("tsukikage", [0, 26, 0], mode="jump", pitch=-12, roll=8), TIDE(220, -120)],
     [fire("tsukikage", [0, 0, -110], dur=1.6, spread=25), {"t": 1.0, "do": "boost", "actor": "tsukikage", "dur": 1.8}],
     cam([18, 22, 24], [0, 34, 0], fov=46), "Tsukikage hanging in the air on her jets, firing down")
shot("shell_hit", [herd("tide", "tank", 120, [0, 0, 0], [60, 30])],
     [{"t": 2.3, "do": "boom", "at": [0, 0, 0], "size": 30}, {"t": 2.4, "do": "cull", "herd": "tide", "at": [0, 0, 0], "r": 20}],
     cam([30, 6, 60], [0, 8, 0], fov=40), "a shell landing in the middle of them")
# --- THE INTERLUDE (quiet) -------------------------------------------------------------------------------------------
shot("quiet_line", [tsf("kagari", [-14, 0, 0], yaw=10), tsf("hayabusa", [0, 0, 6]), tsf("tsukikage", [14, 0, 2], yaw=-10),
                    herd("dead", "tank", 70, [0, 0, -80], [90, 40], attrition=[[0, 0.5, 1.0]])],
     [], cam([-22, 4, -36], [0, 11, 0], fov=40), "the three of them standing among the dead, smoke drifting")
shot("aftermath", [herd("dead", "tank", 120, [0, 0, 0], [70, 40], attrition=[[0, 0.5, 1.0]]), herd("deadg", "grappler", 14, [0, 0, -10], [60, 30], attrition=[[0, 0.5, 1.0]])],
     [], cam([0, 2.5, 40], [0, 2, -40], fov=40), "the strand, the dead, quiet")
# --- THE PRESENT: THE HEAVY LASERS AND THEIR FORTS --------------------------------------------------------------------
HLS = [one("hl1", "heavy_laser", [-60, 0, -40], yaw=0, mid=14), one("hl2", "heavy_laser", [70, 0, -60], yaw=0, mid=14)]
FORTS = [one("f1", "fort", [-150, 0, 120], yaw=0, mid=32), one("f2", "fort", [10, 0, 140], yaw=0, mid=32), one("f3", "fort", [170, 0, 110], yaw=0, mid=32)]
shot("hl_charge", [HLS[0]], [{"t": 0.0, "do": "charge", "actor": "hl1", "dur": 3.0}],
     cam([-48, 6, -20], [-60, 16, -40], fov=40), "a Heavy Laser-class charging, close, its eye flaring")
shot("hl_wall", HLS + FORTS + [herd("tide", "tank", 160, [0, 0, 220], [260, 80])],
     [{"t": 0.2, "do": "charge", "actor": "hl1", "dur": 1.8}, {"t": 2.0, "do": "hl_fire", "actor": "hl1", "dur": 1.0},
      {"t": 2.0, "do": "beam", "from": {"actor": "hl1", "offset": [0, 20, -2]}, "to": [400, 30, 3000], "dur": 1.0, "width": 5}],
     cam([60, 8, 480], [0, 30, 40], fov=46), "the wall of Fort-class, the Heavy Lasers behind, a beam")
shot("beam_hit", [{"id": "a6", "kind": "a6", "seabed": True, "mid": 8, "keys": still([0, 0, 0], yaw=0)}],
     [{"t": 2.2, "do": "beam", "from": [-300, 30, -2500], "to": {"actor": "a6", "offset": [0, 10, 0]}, "dur": 1.0, "width": 5},
      {"t": 2.45, "do": "boom", "at": {"actor": "a6", "offset": [0, 10, 0]}, "size": 26}],
     cam([60, 6, 60], [0, 10, 0], fov=40), "a beam burning through an A-6")
shot("beam_far", [tsf("shirasagi", [0, 0, 0], yaw=180), herd("tide", "tank", 60, [0, 0, 60], [80, 30])],
     [{"t": 2.2, "do": "beam", "from": [0, 30, -2500], "to": [300, 20, 900], "dur": 1.0, "width": 4},
      {"t": 2.3, "do": "boom", "at": [300, 20, 900], "size": 40}],
     cam([10, 8, 30], [0, 16, -400], fov=50), "a beam across the sky, the fleet hit far off")
shot("forts_low", FORTS + [herd("tide", "tank", 140, [0, 0, 60], [220, 60])],
     [], cam([0, 3, -120], [0, 40, 120], fov=60), "the Fort-class from below, towering")
shot("fort_over_tsf", [one("f1", "fort", [0, 0, -30], yaw=180, mid=32), tsf("ibuki", [0, 0, 20], yaw=180)],
     [fire("ibuki", {"actor": "f1", "offset": [0, 26, 0]}, dur=1.6, spread=4)],
     cam([12, 4, 50], [0, 30, -20], fov=50), "a Fort-class over Ibuki's machine, her firing up at it")
shot("tsf_down", [tsf("kogarashi", [0, 1.5, 0], yaw=30, pitch=78), herd("tide", "tank", 40, [0, 0, -40], [60, 20])],
     [{"t": 0.5, "do": "boom", "at": [0, 3, 2], "size": 10}],
     cam([20, 8, 24], [0, 3, 0], fov=42), "Kogarashi's machine down, burning")
shot("grappler_on_tsf", [tsf("shigure", [0, 0, 0], yaw=180), one("g1", "grappler", [0, 0, 12], yaw=0, mid=6)],
     [{"t": 1.2, "do": "slam", "actor": "g1"}, fire("shigure", "g1", t=1.0, dur=1.6, spread=2)],
     cam([-14, 5, -10], [0, 7, 6], fov=46), "a Grappler-class on top of Shigure's machine")
# --- ACE ------------------------------------------------------------------------------------------------------------
shot("ace_head", [tsf("ace", [0, 0, 0], sword="one")], [], cam([0, 15.5, -6], [0, 15, 0], fov=34), "Ace's machine's head, close, still")
shot("ace_launch", [tsf("ace", [0, 6, 0], mode="jump", sword="one", pitch=-10), herd("tide", "tank", 60, [0, 0, -120], [80, 30])],
     [{"t": 0.8, "do": "boost", "actor": "ace", "dur": 2.0}, {"t": 1.0, "do": "boom", "at": [0, 0, 4], "size": 14}],
     cam([8, 6, -24], [0, 16, 0], fov=50), "Ace lifting off, the ground blowing out under his jets")
# --- THE BERSERK RUN --------------------------------------------------------------------------------------------------
shot("ace_noe", [tsf("ace", [0, 6, 0], mode="noe", sword="one", pitch=-22), herd("tide", "tank", 140, [0, 0, 0], [70, 60])],
     [{"t": 0.5, "do": "boost", "actor": "ace", "dur": 2.5}], cam([6, 9, -26], [0, 15, 0], fov=54), "Ace screaming in low over them, frontal")
shot("ace_cut_leg", [one("f1", "fort", [0, 0, -30], yaw=180, mid=32), tsf("ace", [-14, 10, -18], mode="noe", sword="one", yaw=-60, roll=-30)],
     [{"t": 2.1, "do": "slash", "actor": "ace", "var": 2}, {"t": 2.45, "do": "sever", "actor": "f1", "leg": 1}],
     cam([-40, 6, 10], [-14, 12, -22], fov=48), "Ace cutting through a Fort-class's leg as he flies under it")
shot("fort_tilts", [{"id": "f1", "kind": "fort", "mid": 32, "keys": still([0, 0, 0], yaw=180, roll=-14)}],
     [{"t": 0.2, "do": "sever", "actor": "f1", "leg": 0}, {"t": 0.2, "do": "sever", "actor": "f1", "leg": 1}],
     cam([60, 8, 70], [0, 25, 0], fov=46), "the Fort-class lurching, its legs gone on one side")
shot("ace_airbrake", [tsf("ace", [0, 12, 0], mode="jump", sword="one", pitch=40, yaw=180)],
     [{"t": 0.6, "do": "boost", "actor": "ace", "dur": 2.4}], cam([14, 14, 26], [0, 22, 0], fov=46), "Ace air-braking hard, jets blazing forward")
shot("ace_aim", [tsf("ace", [0, 0, 0], mode="ground", sword="one"), HLS[0]],
     [{"t": 1.5, "do": "aim", "actor": "ace", "target": {"actor": "hl1", "offset": [0, 16, 0]}, "dur": 1.5}],
     cam([9, 12, -18], [0, 12, 0], fov=42), "Ace turned about, levelling the 120 mm")
shot("cannon", [tsf("ace", [0, 0, 0], mode="ground", sword="one"), one("hl1", "heavy_laser", [0, 0, -260], yaw=0, mid=14)],
     [fire("ace", {"actor": "hl1", "offset": [0, 16, 0]}, t=2.5, dur=0.1, rate=10, arms="left", speed=1100, len=40, flash=4.0, col="#ffe0a0", spread=1)],
     cam([-12, 12, -14], [0, 12, 0], fov=46), "the 120 mm firing")
shot("hl_dies", [one("hl1", "heavy_laser", [0, 0, 0], yaw=0, mid=14)],
     [{"t": 1.6, "do": "kill", "actor": "hl1"}, {"t": 1.6, "do": "boom", "at": [0, 18, 0], "size": 20}],
     cam([-20, 8, -36], [0, 14, 0], fov=44), "a Heavy Laser-class blown open")
shot("hl2_dies", [one("hl2", "heavy_laser", [0, 0, 0], yaw=20, mid=14)],
     [{"t": 1.9, "do": "kill", "actor": "hl2"}, {"t": 2.0, "do": "boom", "at": [0, 18, 0], "size": 24}],
     cam([24, 4, -30], [0, 16, 0], fov=48), "the second one")
shot("fort_stab", [one("f2", "fort", [0, 0, -70], yaw=180, mid=32), tsf("ace", [20, 8, 10], mode="jump", sword="one", yaw=180, roll=20)],
     [{"t": 2.0, "do": "stab", "actor": "f2", "at": [0, 6, 6], "dur": 1.0}, {"t": 1.8, "do": "boost", "actor": "ace", "dur": 1.2}],
     cam([-40, 6, 40], [5, 12, -10], fov=50), "the Fort-class's stinger driving into where Ace just was, him dashing clear")
shot("ace_dash", [tsf("ace", [0, 6, 0], mode="jump", sword="one", yaw=90, roll=25)],
     [{"t": 0.8, "do": "boost", "actor": "ace", "dur": 2.2}], cam([4, 12, -22], [0, 15, 0], fov=50), "Ace mid-dash, close")
shot("ace_cut_grappler", [tsf("ace", [0, 0, 0], sword="one"), one("g1", "grappler", [0, 0, -12], yaw=180, mid=6)],
     [{"t": 2.1, "do": "slash", "actor": "ace", "var": 0, "hit": "g1"}, {"t": 2.45, "do": "kill", "actor": "g1"}],
     cam([22, 9, -20], [0, 9, -6], fov=46), "Ace's sword through a Grappler-class")
shot("ace_fire_down", [tsf("ace", [0, 14, 0], mode="jump", sword="one", pitch=-14), herd("tide", "tank", 120, [0, 0, -40], [60, 40])],
     [fire("ace", [0, 0, -40], arms="left", dur=1.6, spread=20)], cam([-10, 18, -22], [0, 24, 0], fov=48), "Ace firing down into them, one handed")
shot("wing_watch", [tsf("kagari", [-8, 0, 0], yaw=-20), tsf("tsukikage", [8, 0, 4], yaw=-10), TIDE(120, -200)],
     [fire("tsukikage", [40, 0, -200], spread=20)], cam([-16, 6, -22], [0, 11, 0], fov=46), "Kagari and Tsukikage holding the line, looking his way")
shot("wing_hold", [tsf("hayabusa", [0, 0, 0], yaw=15), tsf("shirasagi", [-14, 0, 6], yaw=-10), TIDE(200, -180)],
     [fire("hayabusa", [0, 0, -180], spread=20), fire("shirasagi", [-60, 0, -180], spread=20, t=1.3)],
     cam([16, 5, -22], [-4, 10, 0], fov=48), "Hayabusa and Shirasagi holding the rest back")
shot("fort_falls", [one("f1", "fort", [0, 0, 0], yaw=180, mid=32)],
     [{"t": 0.0, "do": "kill", "actor": "f1"}, {"t": 2.3, "do": "boom", "at": [0, 4, 0], "size": 30}],
     cam([50, 6, 70], [0, 18, 0], fov=48), "the Fort-class coming down")
shot("ace_end", [tsf("ace", [0, 0, 0], sword="one", yaw=180), one("f1", "fort", [0, 0, -40], yaw=180, mid=32)],
     [{"t": 0.0, "do": "kill", "actor": "f1"}], cam([0, 9, 26], [0, 14, -10], fov=40), "Ace standing in front of the fallen Fort-class")


def build(sid, sh):
    return {"title": f"TRAILER STILL {sid}", "about": sh["about"], "zone": "hive_naval", "origin": [0, 7880], "length": LEN, "fps": 30,
            "tod": "overcast", "props": False, "actors": sh["actors"],
            "events": sorted(sh["events"], key=lambda e: e["t"]), "camera": sh["camera"]}


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    want = sys.argv[1:] or list(SHOTS)
    for sid in want:
        with open(os.path.join(OUT, sid + ".json"), "w", encoding="utf8", newline="\n") as f:
            json.dump(build(sid, SHOTS[sid]), f, indent=1)
            f.write("\n")
    print(len(want), "shots ->", OUT)
