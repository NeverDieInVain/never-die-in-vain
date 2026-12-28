import json, math
p = "tools/trailer/trailer_scenes.json"
d = json.load(open(p, encoding="utf8"))
P = []
herd_noe = [{"kind": "tank", "count": 420, "at": [0, 800], "spread": 280, "active": False},
            {"kind": "warrior", "count": 140, "at": [-60, 700], "spread": 220, "active": False},
            {"kind": "grappler", "count": 16, "at": [40, 900], "spread": 200, "active": False},
            {"kind": "destroyer", "count": 12, "at": [0, 1050], "spread": 180, "active": False}]
herd_deep = []
for k, z in enumerate((700, 1250, 1800, 2350, 2900)):
    herd_deep.append({"kind": "tank", "count": 150, "at": [(-1) ** k * 40, z], "spread": 260, "active": False})
    herd_deep.append({"kind": "warrior", "count": 50, "at": [(-1) ** k * -50, z - 120], "spread": 200, "active": False})
    herd_deep.append({"kind": "grappler", "count": 6, "at": [(-1) ** k * 30, z + 100], "spread": 160, "active": False})
    herd_deep.append({"kind": "destroyer", "count": 4, "at": [0, z + 200], "spread": 150, "active": False})
weave = []
t = 0.9
side = "d"
while t < 26:
    weave.append({"t": round(t, 2), "do": "auto", "set": {side: 1}, "clear": ["a" if side == "d" else "d"]})
    side = "a" if side == "d" else "d"
    t += 1.15
W3 = lambda: [{"slot": 1, "at": [-34, 26], "tough": True}, {"slot": 2, "at": [30, 18], "tough": True}, {"slot": 3, "at": [0, 52], "tough": True}]
P.append({"id": "tr6_weave", "name": "TRAILER v6: WEAVING NOE THROUGH THE HERD",
          "about": "The drop: the flight flat out on the deck over a valley-filling herd, weaving left and right (the autopilot's strafe keys swapped every 1.15 s), weapons free.",
          "canon_wing": True, "player": {"state": "noe", "speed": 115, "invuln": True, "prey": False},
          "wing": W3(), "beta": herd_deep, "triggers": weave, "view": "cockpit"})
P.append({"id": "tr6_weave_fp", "name": "TRAILER v6: WEAVING NOE, FROM THE SEAT",
          "about": "As tr6_weave without the autopilot weave (the keys come from --realkeys, so the hands move).",
          "canon_wing": True, "player": {"state": "noe", "speed": 115, "invuln": True, "prey": False},
          "wing": W3(), "beta": herd_deep, "view": "cockpit"})
P.append({"id": "tr6_lone", "name": "TRAILER v6: THE LONE ACE",
          "about": "One TSF in the RED ACE scheme, a Type-79 drawn in each hand, standing its ground as a herd charges it from 650 m (you hidden far behind).",
          "player": {"state": "ground", "invuln": True, "prey": False},
          "wing": [{"slot": 2, "at": [0, 90], "tough": True, "park": True, "livery": "RED ACE", "hand_sword": "both", "class": "ACE", "ace": "kenjutsu"}],
          "beta": [{"kind": "destroyer", "count": 7, "near": "wing:2", "at": [-90, 650], "spread": 80, "layout": "line", "step": [30, 0], "prey": "wing:2"},
                   {"kind": "tank", "count": 260, "near": "wing:2", "at": [0, 720], "spread": 220, "prey": "wing:2"},
                   {"kind": "warrior", "count": 120, "near": "wing:2", "at": [0, 680], "spread": 200, "prey": "wing:2"},
                   {"kind": "grappler", "count": 8, "near": "wing:2", "at": [0, 760], "spread": 160, "prey": "wing:2"}],
          "view": "cockpit"})
wing, allies = [], []
R = 17.0
for k in range(8):
    ang = k * 45.0
    x, a = R * math.sin(math.radians(ang)), R * math.cos(math.radians(ang))
    e = {"at": [round(x, 1), round(a, 1)], "tough": True, "post": True, "face": ang}
    if k < 3:
        e["slot"] = k + 1
        wing.append(e)
    else:
        e["livery"] = "ROYAL GUARD"
        e["callsign"] = "GUARD%d" % (k - 2)
        allies.append(e)
beta = []
for ang in (0, 90, 180, 270):
    x, a = 270 * math.sin(math.radians(ang)), 270 * math.cos(math.radians(ang))
    beta.append({"kind": "tank", "count": 70, "at": [round(x), round(a)], "spread": 120, "prey": None})
    beta.append({"kind": "warrior", "count": 40, "at": [round(x * 0.9), round(a * 0.9)], "spread": 100, "prey": None})
beta.append({"kind": "grappler", "count": 6, "at": [0, 300], "spread": 100, "prey": None})
beta.append({"kind": "grappler", "count": 4, "at": [0, -300], "spread": 100, "prey": None})
P.append({"id": "tr6_ring", "name": "TRAILER v6: BACK TO BACK",
          "about": "Eight TSFs in a ring, back to back, firing outward (Kurenai's wing and a Royal Guard flight in purple), the herd coming in on every side; you hidden in the middle (--trcam=me:orbit).",
          "canon_wing": True, "weather": "overcast", "player": {"state": "ground", "invuln": True, "prey": False},
          "wing": wing, "allies": allies, "beta": beta, "view": "cockpit"})


def brawl(id_, name, liv):
    w = [{"slot": 1, "at": [-50, 20], "tough": True}, {"slot": 2, "at": [30, 40], "tough": True}, {"slot": 3, "at": [-10, 70], "tough": True}]
    if liv:
        for e in w:
            e["livery"] = liv
    return {"id": id_, "name": name, "about": "tr4_brawl with the flight in its own scheme (trailer v6: squads in their own liveries).",
            "canon_wing": True, "player": {"state": "ground", "invuln": True, "prey": False}, "wing": w,
            "beta": [{"kind": "tank", "count": 70, "at": [0, 330], "spread": 110, "prey": None},
                     {"kind": "warrior", "count": 40, "at": [0, 290], "spread": 90, "prey": None},
                     {"kind": "grappler", "count": 6, "at": [0, 300], "spread": 70, "prey": None},
                     {"kind": "destroyer", "count": 4, "at": [0, 420], "spread": 60, "layout": "line", "step": [30, 0], "prey": None}],
            "view": "cockpit"}


P.append(brawl("tr6_brawl_zero", "TRAILER v6: KURENAI'S WING FIGHTS", None))
P.append(brawl("tr6_brawl_shiden", "TRAILER v6: SHIDEN FLIGHT FIGHTS", "UN BLUE"))
P.append(brawl("tr6_brawl_guard", "TRAILER v6: THE ROYAL GUARD FIGHTS", "ROYAL GUARD"))


def transit(id_, name, liv):
    w = [{"slot": 1, "at": [-40, 30], "tough": True}, {"slot": 2, "at": [40, 20], "tough": True}, {"slot": 3, "at": [0, 60], "tough": True}]
    if liv:
        for e in w:
            e["livery"] = liv
    return {"id": id_, "name": name, "about": "tr4_transit with the flight in its own scheme: NOE over held ground, no BETA.",
            "canon_wing": True, "player": {"state": "noe", "speed": 110, "invuln": True, "prey": False}, "wing": w, "beta": [],
            "weapons": "hold", "weapons_auto": False, "view": "cockpit"}


P.append(transit("tr6_transit_shiden", "TRAILER v6: SHIDEN FLIGHT INTO POSITION", "UN BLUE"))
P.append(transit("tr6_transit_guard", "TRAILER v6: THE ROYAL GUARD INTO POSITION", "ROYAL GUARD"))
P.append(transit("tr6_transit_zero", "TRAILER v6: KURENAI'S WING INTO POSITION", None))
P.append({"id": "tr6_fort_fp", "name": "TRAILER v6: UNDER THE FORT-CLASS",
          "about": "NOE at 55 m/s straight at a Fort-class 330 m ahead and on under its belly (you invulnerable).",
          "weather": "clear", "player": {"state": "noe", "speed": 55, "invuln": True, "prey": False},
          "fort": {"at": [4, 330]}, "beta": [], "view": "cockpit"})
P.append({"id": "tr6_fort_wing", "name": "TRAILER v6: THE WING PAST THE FORT-CLASS",
          "about": "Kurenai's wing at NOE on your wing, straight at a Fort-class 600 m ahead and under it, the herd round its feet.",
          "canon_wing": True, "weather": "clear", "player": {"state": "noe", "speed": 120, "invuln": True, "prey": False},
          "wing": [{"slot": 1, "at": [-30, 26], "tough": True}, {"slot": 2, "at": [26, 18], "tough": True}, {"slot": 3, "at": [0, 48], "tough": True}],
          "fort": {"at": [0, 600]},
          "beta": [{"kind": "tank", "count": 160, "at": [0, 700], "spread": 200, "active": False},
                   {"kind": "warrior", "count": 60, "at": [0, 640], "spread": 160, "active": False}],
          "view": "cockpit"})
P.append({"id": "tr6_fort_sword", "name": "TRAILER v6: A SWORD AT THE FORT-CLASS'S KNEES",
          "about": "NOE at 70 m/s at a Fort-class 300 m ahead, the Type-79 on its pylon ([5] draws it out to the right): drive-by cuts at its knees.",
          "weather": "clear", "player": {"state": "noe", "speed": 70, "invuln": True, "prey": False, "unarmed": True, "pintles": "empty"},
          "fort": {"at": [-14, 300]}, "beta": [], "view": "cockpit"})
P.append({"id": "tr6_midfight", "name": "TRAILER v6: LASERED MID-FIGHT",
          "about": "In jump mode 22 m over a Grappler and Tank-class pack, guns on them and strafing; at 3.2 s a Laser-class beam is on your machine.",
          "canon_wing": True, "weather": "overcast", "player": {"state": "hover", "alt": 22, "invuln": True, "prey": False},
          "wing": [{"slot": 1, "at": [-60, 30], "tough": True}, {"slot": 2, "at": [50, 20], "tough": True}],
          "beta": [{"kind": "grappler", "count": 6, "at": [0, 90], "spread": 40, "prey": None},
                   {"kind": "tank", "count": 80, "at": [0, 140], "spread": 90, "prey": None},
                   {"kind": "warrior", "count": 40, "at": [0, 120], "spread": 80, "prey": None}],
          "triggers": [{"t": 0.2, "do": "aim", "group": 0}, {"t": 0.4, "do": "auto", "set": {"d": 1}},
                       {"t": 1.7, "do": "auto", "set": {"a": 1}, "clear": ["d"]}, {"t": 3.2, "do": "lasered"}],
          "view": "cockpit"})
P.append(dict(P[[x["id"] for x in P].index("tr6_fort_sword")], id="tr6_fort_sword2",
              name="TRAILER v6: A SWORD AT THE FORT-CLASS'S KNEES (RIGHT)", fort={"at": [16, 300]}))
lw, la = [], []
for k, x in enumerate((-90, -60, -30, 30, 60, 90)):
    e = {"at": [x, 6 if k % 2 else 0], "tough": True, "post": True, "face": 0}
    if k < 3:
        e["slot"] = k + 1
        lw.append(e)
    else:
        e["livery"] = "UN BLUE"
        e["callsign"] = "SHIDEN%d" % (k - 2)
        la.append(e)
P.append({"id": "tr6_line", "name": "TRAILER v6: HOLD THE LINE",
          "about": "Six TSFs on a line 180 m wide, feet planted on their posts (Kurenai's wing and Shiden Flight), a herd with a Destroyer-class line charging it from 520 m; you hidden in the middle (--trcam=me:low).",
          "canon_wing": True, "weather": "clear", "player": {"state": "ground", "invuln": True, "prey": False},
          "wing": lw, "allies": la,
          "beta": [{"kind": "destroyer", "count": 6, "at": [0, 560], "spread": 120, "layout": "line", "step": [32, 0], "prey": None},
                   {"kind": "tank", "count": 160, "at": [0, 520], "spread": 200, "prey": None},
                   {"kind": "warrior", "count": 80, "at": [0, 480], "spread": 160, "prey": None},
                   {"kind": "grappler", "count": 8, "at": [0, 600], "spread": 140, "prey": None}],
          "view": "cockpit"})
for sid, fx in (("tr6_fort_knee_a", 20), ("tr6_fort_knee_b", 27)):
    P.append({"id": sid, "name": "TRAILER v6: A FLY-BY AT THE FORT-CLASS'S KNEES (%d M)" % fx,
              "about": "Jump mode 28 m up (the knees' height), the Type-79 drawn out to the right ([5]), boosting forward past a Fort-class's legs %d m to the right: a cut through a knee takes the leg off." % fx,
              "weather": "clear", "player": {"state": "hover", "alt": 28, "invuln": True, "prey": False, "unarmed": True, "pintles": "empty"},
              "fort": {"at": [fx, 230]}, "beta": [],
              "triggers": [{"t": 0.5, "do": "auto", "set": {"w": 1, "boost": True, "dodge": False}}], "view": "cockpit"})
ids = {x["id"] for x in P}
d["presets"] = [x for x in d["presets"] if x["id"] not in ids] + P
json.dump(d, open(p, "w", encoding="utf8", newline="\n"), indent=1, ensure_ascii=False)
print(len(d["presets"]))
