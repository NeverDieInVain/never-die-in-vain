"""Trailer v10 scenes (docs/trailer_plan_v10.md): the tr10_* presets in tools/trailer/trailer_scenes.json.
The Developer on v9: the Fort-class's stinger looked odd front on (fixed in fort_v1.py: re-shoot every shot showing
it), the TSF's legs curled back jetting straight up (mech_model.gd: the climb's neutral hang: re-shoot the climbs),
hold a beat of the cockpit death before the cut, and v9's weak spots: the hazy Minato ship shot, the crowd and the
pod reading small, and a trench shot with real trenches (the army's DEFENCES trench sections, LASERJAGD).
Run from the repo root: python tools/trailer/scenes_v10.py"""
import json

p = "tools/trailer/trailer_scenes.json"
d = json.load(open(p, encoding="utf8"))
P = []

KITA_FIELDS = {"x": 600, "z": 2400, "yaw": 0}  # the paddies north of the Midori line

# --- the climb (the Developer on v9 at 1:48: "jetting straight up ... the legs always curl behind slightly") ---
P.append({"id": "tr10_climb", "name": "TRAILER v10: STRAIGHT UP ON THE JUMP UNITS",
          "about": "02 standing in the paddies; on --wing-climb=2@<s> it lifts straight up to 150 m on the jump units (no forward speed): the climb's leg posture.",
          "zone": "kitayama", "start": KITA_FIELDS, "canon_wing": True, "weather": "clear",
          "player": {"state": "ground", "invuln": True, "prey": False},
          "wing": [{"slot": 2, "at": [0, 70], "tough": True}],
          "beta": [], "weapons": "hold", "weapons_auto": False, "view": "cockpit"})

# --- a real trench line (v9's trench shot was dev_frontline's; the Midori line in story_01 has none of its own): LASERJAGD's
# DEFENCES (data/sorties/laserjagd/sortie.json: a two-row fire trench across the valley floor, the garrison, the line's MBTs
# and IFVs (vehicles v2)) while the line is engaged; filmed with the defences' showcase camera (--dcam=ground / noe) ---
P.append({"id": "tr10_trench", "name": "TRAILER v10: THE NAKAMURA LINE'S TRENCHES, ENGAGED",
          "about": "Modular LASERJAGD crossing the Nakamura Line while it's engaged (as lj_line_engaged): the fire trench, its infantry, the line's tanks and IFVs. Film with --chase --dcam=ground|noe|tsf.",
          "story": {"mission": "hunt_laser",
                    "roll": "zone:kitayama,start:farp,front:engaged,push:valley1,find:exact,arty:none,kill:assault,exit:bomb,extra:none,rtb:home",
                    "seed": 7, "beat": "front_eng"},
          "view": "chase"})

ids = {x["id"] for x in P}
d["presets"] = [x for x in d["presets"] if x["id"] not in ids] + P
json.dump(d, open(p, "w", encoding="utf8", newline="\n"), indent=1, ensure_ascii=False)
print(len(d["presets"]))
