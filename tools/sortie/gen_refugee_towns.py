"""REFUGEE EXTRACTION's towns: writes the "evac" block of the zone role tables
(data/sorties/zones/kitayama.json, coast.json) in place: each town's muster, lot, districts, roads
out, exit, the BETA's ways in (axes, with a fire-mission point and a near point computed), the army's
positions, the complications' places, the ways in from the starts (via), "strike" (where a
Destroyer-class charge goes for: the road out's first points; by sea, the way down to the quay), and
the zone's "evac_by" ("sea": the coast, ship after ship from the quay, no buses: the Developer
2026-10-22). Every other key of the table is kept as it is. Check the ground with
tools/sortie/evac_probe.gd after editing.   python tools/sortie/gen_refugee_towns.py
"""
import json, os
from collections import OrderedDict
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
doc = ("REFUGEE EXTRACTION (data/sorties/refugee/, docs/sortie_modules.md): the towns a refugee sortie can evacuate, by the TOWN stage's "
       "variant (large / small / port). Packs name these as role:town.<key> (the rolled town's). c/r the town; muster the bus station "
       "(where the crowds walk to and the convoys load); lot where the convoys wait (on the road out); districts where the crowds come "
       "from; routes.main / routes.alt the roads out (alt: the bridge is down); exit where a vehicle counts as out (behind the army's "
       "line); axes.main / flank / sea the BETA's ways in (from: where a wave forms up out of sight, to: the town's edge it goes for); "
       "hold the flight's first post; arrive where the flight comes in; army the outskirts' positions (face deg, 0 north, 90 west); "
       "high the high ground a Laser-class group sets up on; trapped the district civilians get cut off in; breakdown / bridge places "
       "on the main road; bay (by sea) where packs come up out of the water by the piers; strike where a Destroyer-class charge goes for (the road out's first points; by sea the way down to the quay); "
       "port (Minato): berths for the ships and their way out to sea. lines: per-town takes of the generic lines (aliases); names: the "
       "town's own words for the packs' {evac_watch} {evac_guard} {hold_obj} {hold2_obj} {hold_label} {trapped_key} (sortie.json "
       "evac_names: by road). evac_by (the table's): sea = every town here goes by ship from the quay, no buses (the coast: the Developer "
       "2026-10-22, \"for this map they should just go by ship\"; only Minato has a quay, so the coast rolls Minato).")
kit = OrderedDict()
kit["large"] = {
  "name": "NAKAMURA", "name_ja": "中村", "c": [-300, -1000], "r": 340,
  "muster": [-320, -900], "lot": [-240, -600],
  "districts": [[-520, -1250], [-60, -1220], [-620, -860], [-80, -780]],
  "routes": {"main": [[-240, -600], [-196, -500], [-55, 0], [77, 500], [197, 1000], [304, 1500], [397, 2000], [445, 2300]],
             "alt": [[-240, -600], [-480, -250], [-250, 150], [25, 300], [445, 2300]]},
  "exit": [445, 2300],
  "axes": {"main": {"from": [-800, -5400], "to": [-420, -1480], "name": "NORTH", "name_ja": "北", "side": "N"},
           "flank": {"from": [1700, -3600], "to": [120, -1320], "name": "THE ISHIDA VALLEY", "name_ja": "石田渓谷", "side": "E"}},
  "hold": [-380, -1620], "arrive": [-150, 400],
  "army": [{"at": [-520, -1700], "face": 0}, {"at": [380, -1450], "face": -35}],
  "high": [-3150, -1900], "trapped": [-660, -1320], "breakdown": [197, 1000], "bridge": [-120, -260],
  "lines": {}
}
kit["small"] = {
  "name": "KAMIYAMA", "name_ja": "上山", "c": [640, 4000], "r": 230,
  "muster": [620, 3980], "lot": [619, 4300],
  "districts": [[480, 3820], [800, 3840], [460, 4120], [790, 4130]],
  "routes": {"main": [[619, 4300], [627, 4800], [618, 5500], [600, 6000], [576, 6500], [548, 7000], [525, 7400]],
             "alt": [[619, 4300], [420, 4600], [430, 4950], [624, 5200], [525, 7400]]},
  "exit": [525, 7400],
  "axes": {"main": {"from": [-100, -1600], "to": [600, 3650], "name": "NORTH - THROUGH THE LINE", "name_ja": "北・防衛線突破", "side": "N"},
           "flank": {"from": [-3300, 2700], "to": [320, 3950], "name": "THE WEST", "name_ja": "西", "side": "W"}},
  "hold": [600, 3480], "arrive": [640, 5100],
  "army": [{"at": [300, 3350], "face": 0}, {"at": [1000, 3420], "face": 0}],
  "high": [-2100, 2900], "trapped": [440, 3800], "breakdown": [600, 6000], "bridge": [627, 4750],
  "lines": {}
}
co = OrderedDict()
co["large"] = {
  "name": "HAMAMACHI", "name_ja": "浜町", "c": [-3100, -4500], "r": 360,
  "muster": [-3100, -4450], "lot": [-3080, -4150],
  "districts": [[-3350, -4750], [-2850, -4780], [-3400, -4300], [-2800, -4300]],
  "routes": {"main": [[-3080, -4150], [-3100, -3600], [-2000, -3392], [-1000, -3203], [-300, -3070]],
             "alt": [[-3080, -4150], [-2700, -4050], [-2350, -3700], [-2000, -3392], [-300, -3070]]},
  "exit": [-300, -3070],
  "axes": {"main": {"from": [-8200, -5300], "to": [-3520, -4520], "name": "THE DELTA", "name_ja": "三角州", "side": "W"},
           "flank": {"from": [-5200, -6100], "to": [-3330, -4870], "name": "THE WEST DUNES", "name_ja": "西の砂丘", "side": "N"},
           "sea": {"from": [-1700, -9300], "to": [-2950, -4880], "name": "THE BEACH", "name_ja": "浜", "side": "N"}},
  "hold": [-3150, -4980], "arrive": [-2950, -3500],
  "army": [{"at": [-3560, -4720], "face": 90}, {"at": [-3000, -4950], "face": 0}],
  "high": [-2000, -6100], "trapped": [-3360, -4720], "breakdown": [-2000, -3392], "bridge": [-3090, -3700],
  "lines": {}
}
co["small"] = {
  "name": "NISHIHAMA", "name_ja": "西浜", "c": [-6400, -2700], "r": 220,
  "muster": [-6400, -2650], "lot": [-6280, -2920],
  "districts": [[-6560, -2830], [-6230, -2850], [-6580, -2560], [-6220, -2560]],
  "routes": {"main": [[-6280, -2920], [-6150, -3323], [-5600, -3373], [-5000, -3427], [-4400, -3482]],
             "alt": [[-6280, -2920], [-6150, -3323], [-5600, -3170], [-5300, -3400], [-4400, -3482]]},
  "exit": [-4400, -3482],
  "axes": {"main": {"from": [-9600, -5000], "to": [-6680, -2900], "name": "THE DELTA", "name_ja": "三角州", "side": "W"},
           "flank": {"from": [-5300, -6000], "to": [-6300, -2960], "name": "THE BEACH ROAD", "name_ja": "浜の道", "side": "N"},
           "sea": {"from": [-5200, -9200], "to": [-6200, -2980], "name": "THE WEST BEACH", "name_ja": "西の浜", "side": "N"}},
  "hold": [-6480, -3060], "arrive": [-6000, -1800],
  "army": [{"at": [-6820, -2980], "face": 60}, {"at": [-6020, -3100], "face": 0}],
  "high": [-5600, -5950], "trapped": [-6560, -2820], "breakdown": [-4900, -3436], "bridge": [-5600, -3373],
  "lines": {}
}
co["port"] = {
  "name": "MINATO", "name_ja": "港", "c": [5000, -3150], "r": 380, "style": "port",
  "muster": [5000, -3480], "lot": [4700, -2850],
  "districts": [[4700, -3150], [5300, -3150], [4800, -2900], [5250, -2950]],
  "routes": {"main": [[4700, -2850], [4700, -2442], [3800, -2567], [2850, -2700], [2584, -2724], [2662, -2000], [2782, -1000]],
             "alt": [[4700, -2850], [4950, -2250], [4300, -2050], [3800, -2567], [2850, -2700], [2584, -2724], [2662, -2000], [2782, -1000]]},
  "exit": [2782, -1000],
  # (REFUGEE v3, the Developer 2026-10-23: "BETA show up by the water in HUGE numbers": by sea every way in is a LAND
  # front, inland: along the headland from the east and across the paddies from the west, never out of the bay behind
  # the quay. No "sea" axis here: threat "sea" needs one (town:axes.sea) and falls back to "two")
  "axes": {"main": {"from": [8700, -3100], "to": [5520, -3050], "name": "THE HEADLAND", "name_ja": "岬", "side": "E"},
           # (the paddies' way in kept ~850 m off the ammunition truck by the coast road (Evac._spawn_ammo): from the north-west it
           # ran past it and burned it in every A / S test, the flight winchester and withdrawn)
           "flank": {"from": [1500, -3550], "to": [4430, -3260], "name": "THE PADDIES", "name_ja": "田んぼ", "side": "W"}},
  "hold": [4700, -3380], "arrive": [4300, -2400],
  "army": [{"at": [6000, -3150], "face": -60}, {"at": [4150, -3420], "face": 60}],
  "high": [7800, -4500], "trapped": [5400, -3300], "breakdown": [3500, -2609], "bridge": [4400, -2484],
  "bay": [[4600, -3950], [5400, -3950]],
  "port": {"berths": [[4760, -3730], [5060, -3770], [5360, -3730]], "sail": [[5100, -4400], [5150, -5600], [5000, -7600], [5000, -9800]]},
  "strike": [[4850, -3260], [5000, -3420]],
  "lines": {"st_rf_ev_square": "st_rf_ev_quay", "st_rf_cp_town": "st_rf_cp_quay", "st_rf_01_posts": "st_rf_01_quay",
            "st_rf_01_pair_square": "st_rf_01_pair_quay", "st_rf_ev_grapplers": "st_rf_ev_grapplers_quay"},
  "names": {"evac_watch": "KEEP THE WAY TO THE QUAY OPEN", "evac_guard": "THE QUAY - DON'T LET THEM AT THE SHIPS",
            "hold_obj": "HOLD THE WAY TO THE QUAY", "hold2_obj": "HOLD THE QUAY - THEY'RE COMING HARDER", "hold_label": "HOLD - TOWN TO QUAY",
            "trapped_key": "KILL THE PACK - THEY'LL RUN FOR THE QUAY"}
}
for path, ev, by in [("data/sorties/zones/kitayama.json", kit, "road"), ("data/sorties/zones/coast.json", co, "sea")]:
    raw = open(path, "rb").read().decode("utf8")
    nl = "\r\n" if "\r\n" in raw else "\n"
    old = json.loads(raw, object_pairs_hook=OrderedDict)
    import math
    for t in ev.values():
        if "strike" not in t:
            t["strike"] = t["routes"]["main"][1:3]  # (the road out: a charge goes for the convoys on it)
    for t in ev.values():
        for ax in t["axes"].values():
            fx, fz = ax["from"]; tx, tz = ax["to"]
            d = math.hypot(fx - tx, fz - tz)
            ax["fire"] = [round(tx + (fx - tx) / d * 1300), round(tz + (fz - tz) / d * 1300)]
            ax["near"] = [round(tx + (fx - tx) / d * 450), round(tz + (fz - tz) / d * 450)]
            # (REFUGEE v3's army posts: a strongpoint dug in 260 m out on each way in, facing it)
            ax["post"] = [round(tx + (fx - tx) / d * 260), round(tz + (fz - tz) / d * 260)]
            ax["front"] = [round((fx - tx) / d, 3), round((fz - tz) / d, 3)]
    if "kitayama" in path:
        ev["large"]["via"] = {"pad": [[2050, 10300], [-700, 4000], [-200, 2400]], "farp": [[-400, 2900]], "station": []}
        ev["small"]["via"] = {"pad": [[2050, 10300], [200, 7000]], "farp": [], "station": []}
    else:
        ev["large"]["via"] = {"pad": [[2600, 6000], [2500, 2000], [-2000, 500], [-2600, -1800]], "farp": [[-4200, 2200], [-2600, -300]], "station": []}
        ev["small"]["via"] = {"pad": [[2600, 6000], [2500, 2000], [-2000, 500], [-4800, -300]], "farp": [[-6800, 2300], [-8300, 1300], [-6900, -1200]], "station": []}
        ev["port"]["via"] = {"pad": [[2600, 6000], [2750, 1000], [2800, -1200]], "farp": [[-4200, 2200], [-2000, 500], [2700, -400]], "station": []}
    items = []
    for k, t in ev.items():
        lines = ["   " + json.dumps(kk) + ": " + json.dumps(vv, ensure_ascii=False) for kk, vv in t.items()]
        items.append("  " + json.dumps(k) + ": {\n" + ",\n".join(lines) + "\n  }")
    evac_txt = "{\n" + ",\n".join(items) + "\n }"
    # (the table's text kept as it is round the evacuation's keys: everything before "_evac_doc" and after the
    # "evac" block, e.g. the coast's SEARCH AND DESTROY "snd" table; it used to be cut off at the evac block)
    txt = raw.replace("\r\n", "\n").rstrip()
    block = ',\n "_evac_doc": ' + json.dumps(doc, ensure_ascii=False) + ',\n "evac_by": ' + json.dumps(by) + ',\n "evac": ' + evac_txt
    if '"evac":' in txt:
        i = txt.index(',\n "_evac_doc"')
        j = txt.index('"evac": ', txt.index('\n "evac": {', i)) + len('"evac": ')
        _, end = json.JSONDecoder().raw_decode(txt, j)
        txt = txt[:i] + block + txt[end:] + "\n"
    else:
        txt = txt[:-1].rstrip() + block + "\n}\n"
    json.loads(txt)
    open(path, "wb").write(txt.replace("\n", nl).encode("utf8"))
print("ok")
