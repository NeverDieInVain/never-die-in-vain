"""Trailer v8 scenes (docs/trailer_plan_v8.md): the tr8_* presets in tools/trailer/trailer_scenes.json.
After the drop the Developer wants ultra fast TSF manoeuvres and fighting: NOE burn-and-turns (the wing's own, the
debug scenes' "wflip" / "wspin" triggers, and yours from the seat with the real Q+D / A+E / Q+E chords), a sword
frenzy (an ACE with a Type-79 in each hand in a live mixed pack, and yours from the seat), dodges of a Destroyer-class
charge, rifles firing on the boost. Run from the repo root: python tools/trailer/scenes_v8.py"""
import json

p = "tools/trailer/trailer_scenes.json"
d = json.load(open(p, encoding="utf8"))
P = []
herd = []
for k, z in enumerate((500, 1000, 1500, 2000, 2500, 3000)):
    herd.append({"kind": "tank", "count": 130, "at": [(-1) ** k * 40, z], "spread": 240, "active": False})
    herd.append({"kind": "warrior", "count": 45, "at": [(-1) ** k * -50, z - 120], "spread": 200, "active": False})
    herd.append({"kind": "grappler", "count": 6, "at": [(-1) ** k * 30, z + 100], "spread": 160, "active": False})
    herd.append({"kind": "destroyer", "count": 3, "at": [0, z + 200], "spread": 150, "active": False})


def weave(period=1.3, until=20.0, t=0.6):
    """The hidden lead's weave (the wing holds formation on it): strafing right then LEFT ({"d": -1}: v6's "a" did nothing)."""
    out, s = [], 1
    while t < until:
        out.append({"t": round(t, 2), "do": "auto", "set": {"d": s}})
        s = -s
        t += period
    return out


def flips(slots):
    """Burn-and-turns down the flight, then a spin each: [{"t", "do": "wflip"/"wspin", "who"}]."""
    out = []
    t = 1.2
    for rep in range(3):
        for s in slots:
            out.append({"t": round(t, 2), "do": "wflip", "who": "wing:%d" % s, "s": 1.6})
            t += 0.9
        for s in slots:
            out.append({"t": round(t, 2), "do": "wspin", "who": "wing:%d" % s, "dir": 1 if s % 2 else -1})
            t += 0.5
    return out


def flip_scene(id_, name, liv):
    w = [{"slot": 1, "at": [-30, 22], "tough": True}, {"slot": 2, "at": [26, 16], "tough": True}, {"slot": 3, "at": [0, 44], "tough": True}]
    if liv:
        for e in w:
            e["livery"] = liv
    return {"id": id_, "name": name,
            "about": "NOE flat out over a valley-filling herd, the lead weaving; the wing burn round 180 one after another and fly on backwards firing into it, then spin (wflip / wspin).",
            "canon_wing": True, "player": {"state": "noe", "speed": 120, "invuln": True, "prey": False},
            "wing": w, "beta": herd, "triggers": weave() + flips([2, 1, 3]), "view": "cockpit"}


P.append(flip_scene("tr8_flip", "TRAILER v8: BURN-AND-TURNS OVER THE HERD", None))
P.append(flip_scene("tr8_flip_shiden", "TRAILER v8: SHIDEN FLIGHT BURN-AND-TURNS", "UN BLUE"))
P.append({"id": "tr8_bnt_fp", "name": "TRAILER v8: BURN-AND-TURNS FROM THE SEAT",
          "about": "NOE flat out over the herd, your keys from --realkeys (Q+D, A+E, Q+E, Alt, the boost, the guns): the hands on them.",
          "canon_wing": True, "player": {"state": "noe", "speed": 120, "invuln": True, "prey": False},
          "wing": [{"slot": 1, "at": [-30, 22], "tough": True}, {"slot": 2, "at": [26, 16], "tough": True}, {"slot": 3, "at": [0, 44], "tough": True}],
          "beta": herd, "view": "cockpit"})


def frenzy(id_, name, ace, liv, hands="both"):
    w = {"slot": 2, "at": [0, 120], "class": "ACE", "ace": ace, "hand_sword": hands, "melee": True, "tough": True}
    if liv:
        w["livery"] = liv
    return {"id": id_, "name": name,
            "about": "An ACE with a Type-79 in each hand in the middle of a live mixed pack (Soldier, Tank, Grappler-class all on it): the MELEE AI cutting its way through (you far back, ignored).",
            "canon_wing": True, "weather": "overcast", "player": {"state": "ground", "invuln": True, "prey": False},
            "wing": [w],
            "beta": [{"kind": "warrior", "count": 45, "near": "wing:2", "at": [0, 45], "spread": 45, "prey": "wing:2", "face": "wing:2"},
                     {"kind": "tank", "count": 30, "near": "wing:2", "at": [10, 70], "spread": 50, "prey": "wing:2", "face": "wing:2"},
                     {"kind": "grappler", "count": 4, "near": "wing:2", "at": [0, 90], "spread": 40, "prey": "wing:2", "face": "wing:2"},
                     {"kind": "warrior", "count": 30, "near": "wing:2", "at": [0, -50], "spread": 40, "prey": "wing:2", "face": "wing:2"}],
            "view": "cockpit"}


P.append(frenzy("tr8_frenzy", "TRAILER v8: SWORD FRENZY (BERSERKER)", "berserker", None))
P.append(frenzy("tr8_frenzy_red", "TRAILER v8: SWORD FRENZY (RED ACE)", "kenjutsu", "RED ACE"))
P.append({"id": "tr8_sword_fp", "name": "TRAILER v8: SWORD FRENZY FROM THE SEAT",
          "about": "A Type-79 in each hand, rings of Tank and Soldier-class round you and Grapplers beyond: cuts and the double spin from --realkeys.",
          "weather": "overcast", "player": {"state": "ground", "invuln": True, "prey": False, "hand_sword": "both"},
          "beta": [{"kind": "tank", "count": 10, "at": [0, 0], "layout": "ring", "spread": 9, "prey": None, "hold": True},
                   {"kind": "warrior", "count": 14, "at": [0, 0], "layout": "ring", "spread": 13, "prey": None, "hold": True},
                   {"kind": "grappler", "count": 2, "at": [0, 18], "spread": 6, "prey": None, "hold": True},
                   {"kind": "tank", "count": 40, "at": [0, 70], "spread": 50, "prey": "me"},
                   {"kind": "warrior", "count": 30, "at": [0, -60], "spread": 40, "prey": "me"}],
          "view": "cockpit"})
P.append({"id": "tr8_ddodge", "name": "TRAILER v8: DODGING A DESTROYER-CLASS CHARGE",
          "about": "An ACE gunner in jump mode with a Destroyer-class line charging it from 300 m: it reads the charge and dashes out of it, guns on them.",
          "canon_wing": True, "weather": "clear", "player": {"state": "ground", "invuln": True, "prey": False},
          "wing": [{"slot": 2, "at": [0, 120], "class": "ACE", "ace": "gunner", "tough": True},
                   {"slot": 3, "at": [-40, 100], "class": "ACE", "ace": "gunner", "tough": True, "livery": "ROYAL GUARD"}],
          "beta": [{"kind": "destroyer", "count": 5, "near": "wing:2", "at": [-60, 300], "spread": 60, "layout": "line", "step": [30, 0], "prey": "wing:2"},
                   {"kind": "tank", "count": 60, "near": "wing:2", "at": [0, 360], "spread": 120, "prey": "wing:2"}],
          "view": "cockpit"})
P.append({"id": "tr8_ddodge_fp", "name": "TRAILER v8: A DESTROYER-CLASS CHARGE, FROM THE SEAT",
          "about": "On the legs with a Destroyer-class charging you from 220 m; Alt + a direction dashes out of it (--realkeys).",
          "weather": "clear", "player": {"state": "ground", "invuln": True, "prey": True},
          "beta": [{"kind": "destroyer", "count": 1, "at": [0, 220], "prey": "me"},
                   {"kind": "destroyer", "count": 1, "at": [30, 420], "prey": "me"},
                   {"kind": "tank", "count": 40, "at": [0, 380], "spread": 100, "prey": "me"}],
          "view": "cockpit"})
P.append({"id": "tr8_gunboost_fp", "name": "TRAILER v8: GUNS ON THE BOOST, FROM THE SEAT",
          "about": "Jump mode 16 m up, boosting across a live pack with both rifles firing down into it (--realkeys).",
          "canon_wing": True, "weather": "overcast", "player": {"state": "hover", "alt": 16, "invuln": True, "prey": False},
          "wing": [{"slot": 1, "at": [-50, 30], "tough": True}, {"slot": 2, "at": [45, 20], "tough": True}],
          "beta": [{"kind": "tank", "count": 90, "at": [0, 120], "spread": 90, "prey": None},
                   {"kind": "warrior", "count": 40, "at": [0, 90], "spread": 70, "prey": None},
                   {"kind": "grappler", "count": 5, "at": [0, 110], "spread": 50, "prey": None}],
          "triggers": [{"t": 0.2, "do": "aim", "group": 0}],
          "view": "cockpit"})


def acebrawl(id_, name, liv):
    w = [{"slot": 1, "at": [-50, 20], "tough": True, "class": "ACE", "ace": "gunner"},
         {"slot": 2, "at": [30, 40], "tough": True, "class": "ACE", "ace": "duelist"},
         {"slot": 3, "at": [-10, 70], "tough": True, "class": "ACE", "ace": "steady"}]
    for e in w:
        if liv:
            e["livery"] = liv
    return {"id": id_, "name": name, "about": "tr6_brawl with three ACE pilots (combat quick-dashes all the time, the rotation burns).",
            "canon_wing": True, "player": {"state": "ground", "invuln": True, "prey": False}, "wing": w,
            "beta": [{"kind": "tank", "count": 80, "at": [0, 300], "spread": 110, "prey": None},
                     {"kind": "warrior", "count": 50, "at": [0, 260], "spread": 90, "prey": None},
                     {"kind": "grappler", "count": 8, "at": [0, 280], "spread": 70, "prey": None},
                     {"kind": "destroyer", "count": 4, "at": [0, 420], "spread": 60, "layout": "line", "step": [30, 0], "prey": None}],
            "view": "cockpit"}


P.append(acebrawl("tr8_acebrawl", "TRAILER v8: ACES IN THE BRAWL", None))
P.append(acebrawl("tr8_acebrawl_guard", "TRAILER v8: ROYAL GUARD ACES IN THE BRAWL", "ROYAL GUARD"))
ids = {x["id"] for x in P}
d["presets"] = [x for x in d["presets"] if x["id"] not in ids] + P
json.dump(d, open(p, "w", encoding="utf8", newline="\n"), indent=1, ensure_ascii=False)
print(len(d["presets"]))
