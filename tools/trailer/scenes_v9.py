"""Trailer v9 scenes (docs/trailer_plan_v9.md): the tr9_* presets in tools/trailer/trailer_scenes.json.
The Developer on v8: re-shoot with the better models, more interesting places than the test map, the loadouts firing
("4 x machine guns blazing away") and TSFs being lost ("a wing shot out of the air by Laser-class etc."). These scenes
put the wing over real ground (Kitayama's valley and the Midori line, Asagiri's town and temple: a preset's "zone" and
"start"), fit the board's loadouts by hand (a preset can't name one: GUN SWEEPER = "pylons": "t87", HEAVY SWEEPER =
"ac57", STORM VANGUARD = "t87sword" + a shield on the left, sword + rifle = "hand_sword": "right") and kill wingmen on
cue (no "tough" / "scripted": mortal; --wing-climb=<slot>@<s> takes one over the Laser-class ceiling; "down" with
"no_panic" leaves one on its back for a Destroyer-class or a Grappler; "eject" blows the back door and the pod out).
Run from the repo root: python tools/trailer/scenes_v9.py"""
import json

p = "tools/trailer/trailer_scenes.json"
d = json.load(open(p, encoding="utf8"))
P = []

# Places (yaw 0 faces north, -z).
KITA_KAMIYAMA = {"x": 640, "z": 4700, "yaw": 0}     # south of Kamiyama: over the village, then the Midori line (z 3300)
KITA_FIELDS = {"x": 600, "z": 2400, "yaw": 0}       # the paddies north of the Midori line
ASA_TEMPLE = {"x": -1050, "z": 3150, "yaw": 0}      # Asagiri's south edge: the temple grove (-1150, 2400), then the town
ASA_PADDIES = {"x": -450, "z": 4200, "yaw": 0}      # the basin floor south of Asagiri town


def transit(id_, name, zone, start, liv=None, speed=110):
    w = [{"slot": 1, "at": [-40, 30], "tough": True}, {"slot": 2, "at": [40, 20], "tough": True}, {"slot": 3, "at": [0, 60], "tough": True}]
    if liv:
        for e in w:
            e["livery"] = liv
    return {"id": id_, "name": name, "about": "The wing at NOE over real ground, no BETA: " + name,
            "zone": zone, "start": start, "canon_wing": True, "weather": "clear",
            "player": {"state": "noe", "speed": speed, "invuln": True, "prey": False},
            "wing": w, "beta": [], "weapons": "hold", "weapons_auto": False, "view": "cockpit"}


P.append(transit("tr9_kita_transit", "TRAILER v9: OVER KAMIYAMA TO THE MIDORI LINE", "kitayama", KITA_KAMIYAMA))
P.append(transit("tr9_asa_transit", "TRAILER v9: OVER ASAGIRI'S TEMPLE AND TOWN", "asagiri", ASA_TEMPLE, liv="ROYAL GUARD"))
P.append(transit("tr9_asa_shiden", "TRAILER v9: SHIDEN FLIGHT OVER ASAGIRI", "asagiri", ASA_PADDIES, liv="UN BLUE"))


def pack(near, d0=200, n=1.0):
    return [{"kind": "tank", "count": int(70 * n), "near": near, "at": [0, d0], "spread": 110, "prey": near},
            {"kind": "warrior", "count": int(40 * n), "near": near, "at": [-30, d0 - 40], "spread": 90, "prey": near},
            {"kind": "grappler", "count": int(5 * n), "near": near, "at": [20, d0 + 30], "spread": 60, "prey": near}]


# --- the loadouts firing (Kitayama's paddies north of the Midori line) ---
P.append({"id": "tr9_guns4", "name": "TRAILER v9: GUN SWEEPER, FOUR GUNS",
          "about": "02 an ACE gunner in the GUN SWEEPER fit (the Type-87-P on both pylons): both rifles and both pylon guns into a charging pack.",
          "zone": "kitayama", "start": KITA_FIELDS, "canon_wing": True, "weather": "overcast",
          "player": {"state": "ground", "invuln": True, "prey": False},
          "wing": [{"slot": 2, "at": [0, 120], "class": "ACE", "ace": "gunner", "pylons": "t87", "tough": True},
                   {"slot": 3, "at": [-45, 100], "class": "ACE", "ace": "steady", "pylons": "t87", "tough": True}],
          "beta": pack("wing:2", 260, 1.3), "view": "cockpit"})
P.append({"id": "tr9_guns4_fp", "name": "TRAILER v9: FOUR GUNS FROM THE SEAT",
          "about": "The GUN SWEEPER fit from the seat: T deploys the pylon guns, both triggers held: four guns into the pack (--realkeys).",
          "zone": "kitayama", "start": KITA_FIELDS, "canon_wing": True, "weather": "overcast",
          "player": {"state": "ground", "invuln": True, "prey": False, "pylons": "t87"},
          "wing": [{"slot": 1, "at": [-50, 20], "tough": True}, {"slot": 2, "at": [50, 10], "tough": True}],
          "beta": [{"kind": "tank", "count": 90, "at": [0, 180], "spread": 100, "prey": None},
                   {"kind": "warrior", "count": 50, "at": [0, 140], "spread": 80, "prey": None},
                   {"kind": "grappler", "count": 4, "at": [0, 200], "spread": 50, "prey": None}],
          "triggers": [{"t": 0.2, "do": "aim", "group": 0}], "view": "cockpit"})
P.append({"id": "tr9_mixed", "name": "TRAILER v9: SWORD AND RIFLE, STORM VANGUARD, HEAVY SWEEPER",
          "about": "Three fits in one brawl: 02 a Type-79 in the right hand and the rifle in the left (duelist), 03 STORM VANGUARD (87-P + sword on the pylons, the shield), 01 HEAVY SWEEPER (both 57 mm) on the Grapplers and Destroyers.",
          "zone": "kitayama", "start": KITA_FIELDS, "canon_wing": True, "weather": "overcast",
          "player": {"state": "ground", "invuln": True, "prey": False},
          "wing": [{"slot": 2, "at": [0, 130], "class": "ACE", "ace": "duelist", "hand_sword": "right", "tough": True},
                   {"slot": 3, "at": [-50, 110], "class": "ACE", "ace": "steady", "pylons": "t87sword", "shield": True, "shield_side": "left", "tough": True},
                   {"slot": 1, "at": [55, 100], "class": "ACE", "ace": "gunner", "pylons": "ac57", "tough": True}],
          "beta": [{"kind": "warrior", "count": 40, "near": "wing:2", "at": [0, 50], "spread": 45, "prey": "wing:2"},
                   {"kind": "tank", "count": 40, "near": "wing:2", "at": [10, 80], "spread": 60, "prey": "wing:2"},
                   {"kind": "grappler", "count": 6, "near": "wing:1", "at": [0, 120], "spread": 50, "prey": "wing:1"},
                   {"kind": "destroyer", "count": 3, "near": "wing:1", "at": [-30, 260], "spread": 40, "layout": "line", "step": [30, 0], "prey": "wing:1"},
                   {"kind": "tank", "count": 40, "near": "wing:3", "at": [0, 90], "spread": 60, "prey": "wing:3"}],
          "view": "cockpit"})
P.append({"id": "tr9_heavy", "name": "TRAILER v9: HEAVY SWEEPER, 57 MM ON THE BIG ONES",
          "about": "02 and 03 in the HEAVY SWEEPER fit (57 mm on both pylons) against a Destroyer-class line and Grapplers: the pylon cannons out.",
          "zone": "kitayama", "start": KITA_FIELDS, "canon_wing": True, "weather": "clear",
          "player": {"state": "ground", "invuln": True, "prey": False},
          "wing": [{"slot": 2, "at": [0, 120], "class": "ACE", "ace": "gunner", "pylons": "ac57", "tough": True},
                   {"slot": 3, "at": [-50, 110], "class": "VETERAN", "pylons": "ac57", "tough": True}],
          "beta": [{"kind": "destroyer", "count": 5, "near": "wing:2", "at": [-60, 320], "spread": 60, "layout": "line", "step": [30, 0], "prey": "wing:2"},
                   {"kind": "grappler", "count": 8, "near": "wing:2", "at": [0, 200], "spread": 70, "prey": "wing:2"}],
          "view": "cockpit"})

# --- the losses ---
P.append({"id": "tr9_lased", "name": "TRAILER v9: A FLIGHT LASED OUT OF THE AIR",
          "about": "A flight at NOE over the valley towards a Laser-class group; on --wing-climb cues 01 and 02 pop up over the ceiling one after another and burn (03 behind them stays low: the camera rides it), the hulks falling nose down, trailing fire. Mortal (no tough / scripted).",
          "zone": "kitayama", "start": KITA_KAMIYAMA, "canon_wing": True, "weather": "clear",
          "player": {"state": "noe", "speed": 100, "invuln": True, "prey": False},
          "wing": [{"slot": 1, "at": [-50, 60]}, {"slot": 2, "at": [45, 50]}, {"slot": 3, "at": [0, -20]}],
          "beta": [{"kind": "laser", "count": 10, "at": [0, 1900], "spread": 60, "bring": True, "prey": None},
                   {"kind": "tank", "count": 150, "at": [0, 2000], "spread": 300, "active": False}],
          "weapons": "hold", "weapons_auto": False, "view": "cockpit"})
P.append({"id": "tr9_ddcrush", "name": "TRAILER v9: A DOWNED TSF UNDER A DESTROYER-CLASS CHARGE",
          "about": "02 knocked flat in the paddies (no_panic); a Destroyer-class line charges over it: CRUSHED. 03 firing beside it.",
          "zone": "kitayama", "start": KITA_FIELDS, "canon_wing": True, "weather": "overcast",
          "player": {"state": "ground", "invuln": True, "prey": False},
          "wing": [{"slot": 2, "at": [0, 110], "park": True}, {"slot": 3, "at": [-60, 90], "tough": True}],
          "beta": [{"kind": "destroyer", "count": 4, "near": "wing:2", "at": [-45, 330], "spread": 40, "layout": "line", "step": [30, 0], "prey": "wing:2"},
                   {"kind": "tank", "count": 50, "near": "wing:2", "at": [0, 420], "spread": 120, "prey": "wing:2"}],
          "triggers": [{"t": 0.6, "do": "down", "who": "wing:2", "no_panic": True}], "view": "cockpit"})
P.append({"id": "tr9_grcrush", "name": "TRAILER v9: A GRAPPLER-CLASS ON A DOWNED TSF",
          "about": "02 down among Grappler and Tank-class (no_panic): the Grapplers slam it until the hull gives: CRUSHED.",
          "zone": "kitayama", "start": KITA_FIELDS, "canon_wing": True, "weather": "overcast",
          "player": {"state": "ground", "invuln": True, "prey": False},
          "wing": [{"slot": 2, "at": [0, 110], "park": True}],
          "beta": [{"kind": "grappler", "count": 3, "near": "wing:2", "at": [0, 45], "spread": 15, "prey": "wing:2"},
                   {"kind": "tank", "count": 40, "near": "wing:2", "at": [0, 70], "spread": 50, "prey": "wing:2"}],
          "triggers": [{"t": 0.4, "do": "down", "who": "wing:2", "no_panic": True}],
          "view": "cockpit"})
P.append({"id": "tr9_eject", "name": "TRAILER v9: EJECTION IN THE FIELD",
          "about": "02 with a pack closing at 3 s: the forced self-destruct and eject (ejection v2: the back door, the pod's low arc), the machine going up behind it.",
          "zone": "kitayama", "start": KITA_FIELDS, "canon_wing": True, "weather": "overcast",
          "player": {"state": "ground", "invuln": True, "prey": False},
          "wing": [{"slot": 2, "at": [0, 120], "park": True}],
          "beta": [{"kind": "tank", "count": 60, "near": "wing:2", "at": [0, 190], "spread": 70, "prey": "wing:2"},
                   {"kind": "warrior", "count": 30, "near": "wing:2", "at": [0, 160], "spread": 50, "prey": "wing:2"}],
          "triggers": [{"t": 3.0, "do": "eject", "who": "wing:2"}], "view": "cockpit"})

# --- Minato: a Destroyer-class pack charging down the town's streets at the wing (the quay behind them) ---
P.append({"id": "tr9_minato_dd", "name": "TRAILER v9: DESTROYER-CLASS IN MINATO'S STREETS",
          "about": "Minato (the coast), facing inland from above the quay: 02 and 03 in the streets, a Destroyer-class pack and Tank-class charging down through the houses at them.",
          "zone": "coast", "start": {"x": 5000, "z": -3420, "yaw": 180}, "canon_wing": True, "weather": "overcast",
          "player": {"state": "ground", "invuln": True, "prey": False},
          "wing": [{"slot": 2, "at": [10, 90], "class": "ACE", "ace": "gunner", "tough": True},
                   {"slot": 3, "at": [-45, 70], "class": "VETERAN", "tough": True}],
          "beta": [{"kind": "destroyer", "count": 6, "near": "wing:2", "at": [-75, 380], "spread": 60, "layout": "line", "step": [30, 0], "prey": "wing:2"},
                   {"kind": "tank", "count": 90, "near": "wing:2", "at": [0, 470], "spread": 140, "prey": "wing:2"}],
          "view": "cockpit"})

# --- the Fort-class stinger (the death from the seat, v9: "redo the laser death as a Fort-class stabber death") ---
P.append({"id": "tr9_fort_death", "name": "TRAILER v9: IMPALED BY THE FORT-CLASS, FROM THE SEAT",
          "about": "On the legs in the paddies, guns on a Fort-class walking in at 120 m; its stinger comes out, sways, locks and drives through the front screen (FortClass._impale -> CockpitDeath.impale). Mortal: no invuln.",
          "zone": "kitayama", "start": KITA_FIELDS, "weather": "overcast",
          "player": {"state": "ground", "invuln": False, "prey": True},
          "fort": {"at": [0, 120]},
          "beta": [{"kind": "tank", "count": 40, "at": [0, 220], "spread": 90, "active": False},
                   {"kind": "warrior", "count": 20, "at": [-40, 200], "spread": 70, "active": False}],
          "view": "cockpit"})
P.append(dict(P[-1], id="tr9_fort_death_close", name="TRAILER v9: IMPALED BY THE FORT-CLASS, CLOSE", fort={"at": [0, 80]}))
P.append({"id": "tr9_fort_impale", "name": "TRAILER v9: THE FORT-CLASS RUNS A WINGMAN THROUGH",
          "about": "02 (mortal) on the legs firing at a Fort-class 110 m off: the stinger out, the lock, run through, lifted on the barb and flung aside.",
          "zone": "kitayama", "start": KITA_FIELDS, "canon_wing": True, "weather": "overcast",
          "player": {"state": "ground", "invuln": True, "prey": False},
          "wing": [{"slot": 2, "at": [0, 60], "park": True}],
          "fort": {"at": [0, 150]},
          "beta": [], "view": "cockpit"})

ids = {x["id"] for x in P}
d["presets"] = [x for x in d["presets"] if x["id"] not in ids] + P
json.dump(d, open(p, "w", encoding="utf8", newline="\n"), indent=1, ensure_ascii=False)
print(len(d["presets"]))
