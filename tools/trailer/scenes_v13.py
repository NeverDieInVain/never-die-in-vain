"""Trailer v13 scenes (docs/trailer_plan_v13.md): the tr13_* presets in tools/trailer/trailer_scenes.json.
- tr13_spin: the Developer on v12's 1:52 ("the ace is doing a forward attack, not a 360"): the PLAYER's own Q+E spin
  with a Type-79 in each hand (PilotMech.start_spin: both swords out, it goes round TWICE in SPIN_T, both blades
  cutting), in a ring of held Tank-class as the dojo's TYPE-79 SPIN: A RING OF THEM; filmed from outside
  (--trcam=me:orbit / low), not the seat (v12's seat try clipped into the hull).
- tr13_dash: the HARD DASH into a cut (docs/hard_dash.md): an ACE with dual Type-79s, its foe a held Grappler-class
  well out (70-230 m: Wingman._hd_think's "lunge"), so it slams across the gap on the units, plants and skids, and
  MeleeAI cuts as it arrives; more Grapplers out on other sides for the next ones.
Run from the repo root: python tools/trailer/scenes_v13.py"""
import json

p = "tools/trailer/trailer_scenes.json"
d = json.load(open(p, encoding="utf8"))
P = []

ring = lambda kind, n, r: {"kind": kind, "count": n, "at": [0, 0], "layout": "ring", "spread": r, "prey": None, "hold": True}
P.append({"id": "tr13_spin", "name": "TRAILER v13: YOUR DUAL-SWORD SPIN, A RING OF THEM",
          "about": "You with a Type-79 in each hand in rings of held Tank and Soldier-class: Q+E spins round twice, both blades cutting (film from outside: --trcam=me:...).",
          "weather": "overcast",
          "player": {"state": "ground", "invuln": True, "prey": False, "hand_sword": "both"},
          "beta": [ring("tank", 10, 8), ring("tank", 12, 11), ring("warrior", 14, 14)],
          "view": "chase"})

grap = lambda x, z: {"kind": "grappler", "count": 1, "near": "wing:2", "at": [x, z], "prey": None, "hold": True}
P.append({"id": "tr13_dash", "name": "TRAILER v13: THE HARD DASH INTO A CUT",
          "about": "An ACE with a Type-79 in each hand, its foe a held Grappler-class 150 m off: the hard dash across the gap, the plant and skid, the cut as it arrives; more Grapplers out on other sides.",
          "canon_wing": True, "weather": "clear",
          "player": {"state": "ground", "invuln": True, "prey": False},
          "wing": [{"slot": 2, "at": [0, 120], "class": "ACE", "ace": "kenjutsu", "hand_sword": "both", "melee": True, "tough": True}],
          "beta": [grap(0, 150), grap(-140, 60), grap(130, -40), grap(-60, -150)],
          "view": "cockpit"})

ids = {x["id"] for x in P}
d["presets"] = [x for x in d["presets"] if x["id"] not in ids] + P
json.dump(d, open(p, "w", encoding="utf8", newline="\n"), indent=1, ensure_ascii=False)
print(len(d["presets"]))
