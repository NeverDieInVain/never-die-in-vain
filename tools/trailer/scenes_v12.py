"""Trailer v12 scenes (docs/trailer_plan_v12.md): the tr12_* presets in tools/trailer/trailer_scenes.json.
The Developer on v11: show a 360 sword spin with dual swords after the drop. The game's own move: an AI pilot with a
Type-79 in each hand spins a full 360 cutting round (MeleeAI._spin: the "arc" act, both blades out, PilotMech.SPIN_T)
whenever three or more small BETA are within 15 m of it (MeleeAI.SPIN_SMALL / SPIN_R) and its spin is off cooldown
(SPIN_CD 2.6 s / tactics); from the seat, Q+E with both swords out spins round twice (PilotMech.start_spin).
MeleeAI only spins on foot, and it leaves its feet when six or more small BETA are within 45 m (boost) or its foe is
small with three or more round it (NOE): v12's first tries (live rings at 16-30 m; then 38 held at 9-15 m) had it
flying clear. tr12_spin: a held Grappler-class 22 m off as its foe, eight held Tank-class in a ring round its feet (it spins
into them the moment it engages, ~1.1 s in; tried with the ring 45 m ahead: it jumped in and never spun), and fours of live ones arriving one wave after another, so it spins again and again.
Run from the repo root: python tools/trailer/scenes_v12.py"""
import json

p = "tools/trailer/trailer_scenes.json"
d = json.load(open(p, encoding="utf8"))
P = []

ring = lambda kind, n, r: {"kind": kind, "count": n, "near": "wing:2", "at": [0, 0], "layout": "ring", "spread": r,
                           "prey": None, "hold": True}
P.append({"id": "tr12_spin", "name": "TRAILER v12: THE DUAL-SWORD SPIN",
          "about": "An ACE with a Type-79 in each hand, a held Grappler-class 22 m off, eight held Tank-class round its feet and fours of live ones arriving in waves: the MELEE AI's low 360 spin (both blades) every time three or more are at its feet. You far back, ignored.",
          "canon_wing": True, "weather": "overcast",
          "player": {"state": "ground", "invuln": True, "prey": False},
          "wing": [{"slot": 2, "at": [0, 120], "class": "ACE", "ace": "kenjutsu", "hand_sword": "both", "melee": True, "tough": True}],
          "beta": [ring("tank", 8, 6),
                   {"kind": "grappler", "count": 1, "near": "wing:2", "at": [0, 22], "prey": None, "hold": True}]
                  + [{"kind": "tank", "count": 4, "near": "wing:2", "at": [x, z], "spread": 8, "prey": "wing:2", "face": "wing:2"}
                     for x, z in ((0, 90), (-80, 150), (90, -170), (-60, -240), (40, 300), (-120, 360))],
          "view": "cockpit"})

ids = {x["id"] for x in P}
d["presets"] = [x for x in d["presets"] if x["id"] not in ids] + P
json.dump(d, open(p, "w", encoding="utf8", newline="\n"), indent=1, ensure_ascii=False)
print(len(d["presets"]))
