"""THE SAKAIGAWA LINE, a front-line map (the Developer 2026-11-27: "New map and mission. Using the city builder for placing a few
destroyed and bombed out town, with a front line laid down across the map around its halfway line. The idea is behind the line,
forests are still green, maybe a few tiny intact towns etc, roads still driveable. Beyond the front line, its bombed out, forests
bare, land pitted and cratered, towns and roads destroyed, landscape wrecked. Have the LOD to one side show the sea, as we are
representing the gradual beta incursion, I think the layout should be North south (... beta coming from west)").

Writes data/zones/sakaigawa.json (a zone-builder zone, docs/zone_builder.md), the six towns' plans on THE CITY PLANNER
(data/cities/sakaigawa_<town>.json) and the sorties' role table data/sorties/zones/sakaigawa.json.

The ground (x east; the BETA come from the WEST, -x; the sea is the NORTH edge). NOTE: this file lays the map out with the sea
SOUTH and mirrors it on the way out (flip() below), so "north" / "south" and every z in it read the other way round in game:
  THE LINE        north-south down the map's middle (x ~ 0), from the north range's foot to the shore: trenches, guns, radar
  THE SAKAIGAWA   the river that became the border: out of the north range, down no man's land ~0.9 km west of the line, into the sea
  WEST (theirs)   the wrecked country (the zone's "front_band" deep: FrontBand.deep): craters, bare dead forest, fallow fields; an
                  open plain to ~9 km out, low knolls on it, the OGAMI ridge beyond (the droves come over it); three towns in ruins:
                  KANDA on the old national road (~1 km), ONO to the south-west, NISHIMURA to the north-west
  EAST (ours)     green country: fields, woods, the rear hills in the north-east; three tiny intact towns: YASUDA, MINOSE, FUKUDA;
                  the lateral road (north-south, ~5 km behind the line), the national road east-west through the line, a FARP, the
                  forward airfield pad in the east
  NORTH           the MINAMI-MINE range along the north edge (~900 m)
  SOUTH           the sea (the Seto side): the shore ~z 12,800, the line's south end on the beach

Run: python tools/gen_sakaigawa.py   then bake:
  godot --headless --path . -s tools/gen_zone.gd -- --zone=sakaigawa --preview=<png>
"""
import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gen_takane import town, rect  # noqa: E402  (THE CITY PLANNER's small-town plan writer)

RUIN = {"houses": 0.92, "big": 0.6, "scarred": 0.95, "core": 0.3,
        "_doc": "THE RUINED TOWNS (CityBuild._ruin_pick): months under the guns of both sides, worse than TAKANE's"}

# The line (north to south): [x, z]. FrontBand takes up to 8 points; its end segments run on to the map's edges.
LINE = [[250, -11800], [-150, -8400], [200, -5000], [-100, -1700], [150, 1700], [-200, 5000], [100, 8400], [-100, 11900]]
FRONT_DIR = [-1, 0]  # toward the enemy: west


def line_x(z):
    """The line's x at z."""
    for (x0, z0), (x1, z1) in zip(LINE, LINE[1:]):
        if z0 <= z <= z1:
            return x0 + (x1 - x0) * (z - z0) / (z1 - z0)
    return LINE[0][0] if z < LINE[0][1] else LINE[-1][0]


ROAD = [420.0, 5200.0, 160.0, 2100.0, 0.7, 5200.0]  # the lateral road (north-south behind the line)


def road_x(z):
    a1, p1, a2, p2, ph, x0 = ROAD
    return round(a1 * math.sin(z / p1) + a2 * math.sin(z / p2 + ph) + x0, 1)


# --- the towns (local metres; gen_takane.town) ---
# KANDA: a market town on the old national road (its main street), now rubble: the horde walks through it.
KA_H = [(0, -480, 480, "main"), (-110, -400, 400, "street"), (110, -400, 400, "street"),
        (-200, -300, 200, "lane"), (200, -200, 300, "lane"), (-55, -400, 400, "lane"), (55, -400, 400, "lane")]
KA_V = [(x, -110, 110, "street") for x in (-400, -200, 0, 200, 400)] + \
       [(x, -110, 110, "lane") for x in (-300, -100, 100, 300)] + \
       [(x, -200, -110, "lane") for x in (-300, -200, -100, 0, 100, 200)] + \
       [(x, 110, 200, "lane") for x in (-200, -100, 0, 100, 200, 300)]
KA_D = [{"zone": "suburb", "poly": rect(-560, 560, -250, 250)}, {"zone": "outer", "poly": rect(-240, 240, -70, 70)}]
# a village-town at a crossroads (ONO, NISHIMURA, and the intact ones a little smaller)
V_H = [(0, -300, 300, "main"), (-90, -220, 220, "lane"), (90, -220, 220, "lane"), (-170, -120, 120, "lane")]
V_V = [(0, -170, 160, "street"), (-150, -90, 90, "lane"), (150, -90, 90, "lane"), (-220, -90, 90, "lane"), (220, -90, 90, "lane"),
       (-75, -170, -90, "lane"), (75, -170, -90, "lane")]
V_D = [{"zone": "suburb", "poly": rect(-360, 360, -220, 200)}, {"zone": "outer", "poly": rect(-120, 120, -50, 50)}]
T_H = [(0, -220, 220, "main"), (-80, -150, 150, "lane"), (80, -150, 150, "lane")]
T_V = [(0, -80, 80, "street"), (-150, -80, 80, "lane"), (150, -80, 80, "lane"), (-75, -80, 0, "lane"), (75, 0, 80, "lane")]
T_D = [{"zone": "suburb", "poly": rect(-270, 270, -130, 130)}, {"zone": "outer", "poly": rect(-90, 90, -45, 45)}]

TOWNS = [
    # id, name, name_ja, seed, at, yaw, H, V, D, mid_r, half length along its main street, ruined
    # (KANDA at village size, not KA_*'s ~1 km market town: it stands where the wave is fought, and its 341 buildings were ~1.7 M
    # triangles from a kilometre off: FPS check 2026-11-27. KA_* kept for a bigger town somewhere quieter.)
    ("kanda", "KANDA", "神田", 71, (-4300.0, 300.0), 4.0, V_H, V_V, V_D, 0, 360, True),
    ("ono", "ONO", "大野", 73, (-7900.0, 4700.0), -12.0, V_H, V_V, V_D, 0, 360, True),
    ("nishimura", "NISHIMURA", "西村", 75, (-6600.0, -5600.0), 10.0, V_H, V_V, V_D, 0, 360, True),
    ("yasuda", "YASUDA", "安田", 77, (3900.0, -4300.0), -6.0, T_H, T_V, T_D, 0, 270, False),
    ("minose", "MINOSE", "箕瀬", 79, (7300.0, 700.0), 3.0, V_H, V_V, V_D, 0, 360, False),
    ("fukuda", "FUKUDA", "福田", 81, (4300.0, 6300.0), 8.0, T_H, T_V, T_D, 0, 270, False),
]


def ends(at, yaw, half):
    c, s = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
    return ([round(at[0] - half * c, 1), round(at[1] - half * s, 1)], [round(at[0] + half * c, 1), round(at[1] + half * s, 1)])


# THE SAKAIGAWA LINE's ROLE TABLE (data/sorties/zones/sakaigawa.json): places by role for the modular sorties here, written by
# hand like Kitayama's (SortieGen.derive_roles sorts a front west to east: no good for a north-south line). The front faces WEST
# (front_dir [-1, 0]): everything "ahead" is -x. The horde: one wall of eight slices in two rows across no man's plain,
# 5-6.7 km out from the line and ~5.5 km wide along it (rx its depth, rz its width: the slices' axes aren't turned), marching east.
# Packed 2026-12-05 (the Developer: "bring the density up for the sakaigawa to something around 210": the densest km^2, was ~154;
# Kitayama's ~243): the rows 1 km apart (were 1.5: the slices now touch, as Kitayama's) and 1300 m apart along the line (were
# 1700: they overlap, as Kitayama's). The same BETA on less ground.
HORDE_ZS = (-1950, -650, 650, 1950)


def roles():
    core = [[round(line_x(z), 0), z] for z in (3400, 2550, 1700, 850, 0, -850, -1700, -2550, -3400)]  # (left to right facing the enemy: south to north)
    left = [[round(line_x(z), 0), z] for z in (3400, 4600, 5800, 7000)]
    right = [[round(line_x(z), 0), z] for z in (-3400, -4600, -5800, -7000)]
    allp = list(reversed(left[1:])) + core + right[1:]
    horde = [{"c": [-6200, z + 400], "rx": 500, "rz": 800} for z in HORDE_ZS] + \
            [{"c": [-5200, z], "rx": 500, "rz": 800} for z in HORDE_ZS]
    return {
        "_doc": "Places by ROLE for the modular sorties on THE SAKAIGAWA LINE (data/zones/sakaigawa.json). Written by tools/gen_sakaigawa.py (edit that and re-run it). "
                "The front runs north-south and faces WEST (front_dir [-1, 0]); the BETA come from the west. Coordinates: world metres, x east, z south.",
        "zone": "sakaigawa",
        "chaff_allowed": True,
        "names": {"front_name": "THE SAKAIGAWA LINE", "front_name_ja": "境川防衛線", "post_name": "RADAR HILL", "farp_name": "FARP MINOSE", "alt_name": "SENGEN",
                  "route_valley": "THE OLD NATIONAL ROAD", "route_valley_ja": "旧国道ルート", "route_east": "THE SOUTH PLAIN", "route_east_ja": "南平野ルート",
                  "route_west": "THE NORTH PLAIN", "route_west_ja": "北平野ルート"},
        "start": {
            "pad": {"x": 12400.0, "z": 2600.0, "yaw": 90.0, "ground": True, "home": "pad", "name": "MINOSE FORWARD AIRFIELD", "name_ja": "箕瀬前進飛行場"},
            "farp": {"x": 2700.0, "z": 900.0, "yaw": 90.0, "ground": True, "home": "farp", "name": "FARP MINOSE", "name_ja": "箕瀬前進補給点"},
        },
        "front": {
            "line": core, "front_dir": FRONT_DIR, "c": [350, 0], "cross": [-500, 0], "approach": [1100, 300], "hold": [300, -900], "hold_watch": [-700, -900],
            "assault": [-2000, -400], "assault_far": [-3500, -1100],
            "_positions_doc": "THE LINE'S FORTIFICATIONS (LASERJAGD - THE LINE's defences \"positions\": role:front.positions; scripts/defences.gd prefabs): strongpoints close behind the trench, mortar batteries, heavy gun batteries and rocket batteries deeper, the sector command post by the national road.",
            "positions": [{"prefab": "strongpoint", "at": [round(line_x(z) + 170, 0), z], "front": FRONT_DIR} for z in (-4300, -2150, -250, 2150, 4300)] +
                         [{"prefab": "mortar_battery", "at": [round(line_x(z) + 460, 0), z], "front": FRONT_DIR} for z in (-3800, -1500, 900, 3200)] +
                         [{"prefab": "heavy_battery", "at": [round(line_x(z) + 820, 0), z], "front": FRONT_DIR} for z in (-3000, -700, 1900, 4000)] +
                         [{"prefab": "rockets", "at": [round(line_x(z) + 1500, 0), z], "front": FRONT_DIR} for z in (-2500, 300, 2700)] +
                         [{"prefab": "command", "at": [640, 420], "front": FRONT_DIR}],
            "wide": {"_doc": "the core is the line above, fully manned and deep; the flanks carry it on north and south, thinly held", "core": core, "left": left, "right": right, "all": allp},
            "name": "THE SAKAIGAWA LINE", "name_ja": "境川防衛線",
        },
        "push": {"valley": [[-1600, 200], [-3200, -800], [-4800, -400]], "east": [[-1900, -2400], [-3600, -3900], [-5000, -2700]], "west": [[-1900, 2600], [-3600, 4100], [-5000, 2500]]},
        "push_waves": {"valley": [[-2200, 100], [-3600, -700], [-4700, -200]], "east": [[-2300, -2500], [-3900, -3700], [-4800, -2600]], "west": [[-2300, 2500], [-3900, 3900], [-4800, 2400]]},
        "nest_sites": [{"id": "plain", "name": "NO MAN'S PLAIN", "c": [-6000, 0], "groups": [[-5600, -1700], [-6500, 300], [-5700, 2000]], "search": [-5300, 0]}],
        "_horde_doc": "LASERJAGD - HORDE's wall here (role nest.h0..h7): two rows of four across no man's plain, h0..h3 the back row ~6.2 km out, h4..h7 the front row ~5.2 km out, packed as Kitayama's (2026-12-05); rx the depth (toward the line), rz the width along it.",
        "horde": horde,
        "horde_clusters": [[-5700, -1750], [-5750, -350], [-5650, 950], [-5750, 2200]],
        "search_sector": {"c": [-6000, 0], "r": 2800.0},
        "exit": {"safe_line": [-2400, 0], "extract": [-1500, 200], "extract_alt": [-2700, 6000], "extract_alt_name": "SENGEN", "divert_from": [-3600, 900]},
        "battery": {"guns": [6200, -600], "rockets": [3100, 3300]},
        "rtb": {"pad": [[1500, 700], [9000, 1500]], "farp": [[1500, 800]]},
        "_rtb_doc": "The way home from the front side, home itself not in it (rtb.<start>.out is it reversed: the way out).",
    }


# THE SEA IS NORTH (the Developer 2026-11-27, asked which side the sea was on: "Move it north"). Everything in this file is laid
# out with the sea SOUTH (as first built) and mirrored north-south on the way out: z -> -z for every [x, z] pair and every
# {"x", "z"} point, a rect's z bounds swapped, the lateral road's curve and road_z mirrored, the towns turned the other way
# (their plans are made at the mirrored place in main()), and the line's points put back in left-to-right order facing west
# (south to north), its left and right flanks swapped. So: read coordinates in this file as "z south = toward the MOUNTAINS".
def flip(o, key=""):
    if isinstance(o, dict):
        if o.get("type") == "city":
            return o
        out = {k: flip(v, k) for k, v in o.items()}
        if "x" in o and "z" in o and isinstance(o["z"], (int, float)):
            out["z"] = -o["z"]
        return out
    if isinstance(o, list):
        if key == "rect" and len(o) == 4:
            return [o[0], -o[3], o[2], -o[1]]
        if len(o) == 2 and all(isinstance(v, (int, float)) and not isinstance(v, bool) for v in o):
            return [o[0], -o[1] if o[1] != 0 else o[1]]
        return [flip(v, key) for v in o]
    return o


def flip_zone(zone):
    out = {k: (flip(v, k) if k in ("features", "waypoints", "defences") else v) for k, v in zone.items()}
    a1, p1, a2, p2, ph, x0 = zone["road"]
    out["road"] = [-a1, p1, -a2, p2, -ph, x0]  # (x(z) mirrored: sin(-z/p + ph) = -sin(z/p - ph))
    out["road_z"] = [-zone["road_z"][1], -zone["road_z"][0]]
    return out


def flip_roles(r):
    out = flip(r)
    fr = out["front"]
    fr["line"] = list(reversed(fr["line"]))
    w = fr["wide"]
    w["core"] = list(reversed(w["core"]))
    w["left"], w["right"] = w["right"], w["left"]  # (each still runs outward from the core's end)
    w["all"] = list(reversed(w["all"]))
    return out


def main():
    feats_city = []
    town_at = {}
    stats = []
    for tid, name, name_ja, seed, at, yaw, H, V, D, mid_r, half, ruined in TOWNS:
        plan, outline, c, r = town("sakaigawa_" + tid, seed, (at[0], -at[1]), -yaw, H, V, D, (0, 0), 0, mid_r)  # (flipped: see flip())
        plan["_doc"] = "GENERATED by tools/gen_sakaigawa.py (edit that, not this). A town on THE SAKAIGAWA LINE (%s). Same format as lab_01." % (
            "west of the line: ruined, the zone feature's 'ruin'" if ruined else "behind the line: intact, lived in")
        with open("data/cities/%s.json" % plan["id"], "w", encoding="utf-8", newline="\n") as f:
            json.dump(plan, f, indent=1)
            f.write("\n")
        ft = {"type": "city", "id": tid, "name": name, "name_ja": name_ja, "plan": "res://data/cities/%s.json" % plan["id"],
              "c": c, "r": round(r, 1), "outline": outline, "traffic": False, "cars": not ruined}
        if ruined:
            ft["ruin"] = RUIN
        feats_city.append(ft)
        town_at[tid] = (at, yaw, half)
        stats.append("%s %d/%d" % (tid, len(plan["nodes"]), len(plan["edges"])))

    ka_w, ka_e = ends(*town_at["kanda"])
    on_w, on_e = ends(*town_at["ono"])
    ni_w, ni_e = ends(*town_at["nishimura"])
    ya_w, ya_e = ends(*town_at["yasuda"])
    mi_w, mi_e = ends(*town_at["minose"])
    fu_w, fu_e = ends(*town_at["fukuda"])

    zone = {
        "id": "sakaigawa", "name": "THE SAKAIGAWA LINE", "name_ja": "境川防衛線",
        "about": "A front-line map (the Developer 2026-11-27: 'a front line laid down across the map around its halfway line ... behind the line, forests are still green, maybe a few tiny intact towns etc, roads still driveable. Beyond the front line, its bombed out, forests bare, land pitted and cratered, towns and roads destroyed, landscape wrecked ... the layout should be North south ... beta coming from west'). Written by tools/gen_sakaigawa.py: edit that and re-run it. THE LINE runs north-south down the middle (x ~ 0) from the MINAMI-MINE range's foot to the shore; the BETA hold everything west of it, the wrecked country (front_band deep: craters, dead forest, the ruins of KANDA, ONO and NISHIMURA, the Sakaigawa river in no man's land, the OGAMI ridge far out); east of it the land is still green and lived in (YASUDA, MINOSE, FUKUDA; the lateral road, the national road, the FARP, the forward airfield pad). The sea is the north edge. World coordinates as every zone: x east, z south, metres.",
        "heights": "res://data/zones/sakaigawa_h.bin", "map": "res://data/zones/sakaigawa_map.bin",
        "seed": 7127,
        "chaff_allowed": True,
        "front_band": {"deep": 0.62, "_doc": "THE WRECKED COUNTRY (FrontBand.deep): the war-torn band never thins out on the BETA's side: craters, dead trees and fallow fields to the west edge"},
        "sea": {"level": 0.0, "colour_deep": [0.07, 0.14, 0.18], "colour_shallow": [0.16, 0.33, 0.32], "waves": 0.4},
        "road": ROAD,
        "road_z": [-10800.0, 11600.0],
        "terrain": {"base": 46.0, "roll": 8.0, "rough": 3.5},
        "cover": {"farm": 0.58, "forest": 0.5, "treeline": 900.0, "hill_min": 0.25, "farm_max": 190.0, "trees": 0.6,
                  "tree_near": 90.0, "tree_mid": 240.0, "farm_items": 0.16, "ground_detail": 0.5},
        "farms": 30,
        "defences": {
            "_doc": "THE LINE'S INSTALLATIONS (scripts/seawall_towers.gd, a zone's \"ridge\" sites; the Developer 2026-11-27: 'more fortifications, gun emplacements, radar towers etc really sell the front line aesthetic'): twin-gun batteries dug in ~1 km behind the trenches firing long over them onto the BETA (ridge_front / ridge_reach), radar masts and relay towers on the rises behind. The Laser-class shoot at them when they have a line (lore: advanced technology).",
            "ridge_front": FRONT_DIR, "ridge_reach": 3400.0,
            "ridge": [{"kind": "battery", "at": [round(line_x(z) + dx, 0), z]} for z, dx in ((-5900, 1300), (-3700, 1000), (-1400, 1250), (1500, 1100), (3800, 950), (6100, 1300))] +
                     [{"kind": "radar", "at": q} for q in ([2300, -2500], [2600, -7200], [1900, 5000])] +
                     [{"kind": "comm", "at": q} for q in ([3300, -900], [3600, 2500], [2900, -5200], [3100, 7600])],
        },
        "mountain": {"alt0": 300.0, "alt1": 820.0},
        "features": [
            {"type": "range", "name": "MINAMI-MINE", "pts": [[-17500, -14600], [-9500, -13400], [-2500, -14300], [4500, -13300], [11000, -14000], [17500, -13500]],
             "w": 3600.0, "h": 900.0, "rough": 0.55, "wild": True},
            {"type": "range", "name": "the OGAMI ridge", "pts": [[-12600, -9800], [-11400, -4200], [-12300, 1500], [-11200, 6800], [-12200, 10800]],
             "w": 2300.0, "h": 250.0, "rough": 0.45, "wild": True},
            # (wooded high ground as ranges on wandering spines, not rects: a rect of "wild" hills leaves a ruled forest edge)
            {"type": "range", "name": "the rear hills", "pts": [[9800, -11200], [12200, -8200], [10900, -5200], [13600, -3000], [16800, -3600]],
             "w": 2600.0, "h": 260.0, "rough": 0.4, "wild": True},
            {"type": "range", "name": "the rear hills, east", "pts": [[14800, -11000], [16200, -7000]], "w": 2200.0, "h": 300.0, "rough": 0.4, "wild": True},
            {"type": "range", "name": "the east downs", "pts": [[11200, 5200], [13800, 7600], [12600, 10600]], "w": 2200.0, "h": 150.0, "rough": 0.35, "wild": True},
            {"type": "range", "name": "the south foothills", "pts": [[-10200, -10600], [-6200, -9600], [-2400, -10500], [1800, -9700], [6200, -10600]],
             "w": 1700.0, "h": 170.0, "rough": 0.45, "wild": True},
            {"type": "range", "name": "the far west", "pts": [[-15600, -10500], [-14700, -5200], [-15800, 200], [-14600, 5600], [-15500, 11000]],
             "w": 2100.0, "h": 190.0, "rough": 0.45, "wild": True},
            {"type": "hills", "name": "the country's swells", "rect": [-17000, -12500, 17000, 12000], "h": 36.0, "edge": 800.0, "scale": 1500.0},
            {"type": "basin", "name": "no man's plain", "c": [-5600, 0], "r": 5200.0, "floor": 42.0, "side": 3400.0},
            {"type": "basin", "name": "the rear plain", "c": [4300, 800], "r": 4300.0, "floor": 48.0, "side": 3400.0},
            {"type": "plateau", "name": "knoll: TENJIN", "c": [-5200, -3300], "r": 90.0, "h": 112.0, "edge": 700.0, "wild": "all"},
            {"type": "plateau", "name": "knoll: KOJIN", "c": [-7600, 900], "r": 90.0, "h": 120.0, "edge": 750.0, "wild": "all"},
            {"type": "plateau", "name": "knoll: INARI", "c": [-5400, 3600], "r": 90.0, "h": 108.0, "edge": 650.0, "wild": "all"},
            {"type": "plateau", "name": "knoll: MYOKEN", "c": [-8600, -2900], "r": 90.0, "h": 125.0, "edge": 750.0, "wild": "all"},
            {"type": "plateau", "name": "knoll: SENGEN", "c": [-2900, 6600], "r": 90.0, "h": 98.0, "edge": 600.0, "wild": "all"},
            {"type": "plateau", "name": "rise: RADAR HILL", "c": [2300, -2500], "r": 110.0, "h": 128.0, "edge": 800.0, "wild": "edge"},
            {"type": "plateau", "name": "rise: GUN HILL", "c": [3100, 3300], "r": 140.0, "h": 112.0, "edge": 800.0, "wild": "edge"},
            {"type": "plateau", "name": "rise: MINAMI HILL", "c": [2600, -7200], "r": 110.0, "h": 150.0, "edge": 800.0, "wild": "edge"},
            {"type": "coast", "name": "the north shore", "pts": [[-17500, 12500], [-12500, 13100], [-8000, 12600], [-3500, 12950], [0, 12700], [4200, 13000],
                                                              [8500, 12600], [13000, 13050], [17500, 12700]],
             "sea": [0, 15600], "beach": 70.0, "dunes": 5.0, "dune_w": 240.0, "plain": 1500.0, "shelf": 800.0, "shelf_depth": 7.0, "depth": 55.0, "wiggle": 110.0,
             "cliffs": [{"c": [-13500, 13000], "r": 2600.0, "h": 40.0}, {"c": [13500, 13000], "r": 2800.0, "h": 46.0}]},
            {"type": "islands", "name": "offshore", "list": [{"c": [6200, 15200], "r": 520.0, "h": 38.0}, {"c": [-4800, 15400], "r": 380.0, "h": 26.0},
                                                             {"c": [11800, 15500], "r": 300.0, "h": 20.0}]},
            {"type": "farp", "id": "farp", "c": [2700, 900], "r": 110.0, "start": True, "yaw": 90.0},
            {"type": "pad", "id": "airfield", "c": [12400, 2600], "r": 60.0, "yaw": 90.0},
        ] + feats_city + [
            # the national road: east edge -> MINOSE -> the line -> (the old road, wrecked) -> KANDA -> the west
            {"type": "road", "name": "the national road", "pts": [[15800, 1500], [11500, 1100], mi_e], "w": 9.0, "paved": True},
            {"type": "road", "name": "the national road, forward", "pts": [mi_w, [5300, 500], [2600, 500], [300, 350]], "w": 9.0, "paved": True},
            {"type": "road", "name": "the old national road", "pts": [[-300, 350], [-2200, 250], ka_e], "w": 9.0, "paved": True},
            {"type": "road", "name": "the old road west", "pts": [ka_w, [-7300, 700], [-10200, 300], [-13000, 900], [-15800, 500]], "w": 9.0, "paved": True},
            {"type": "road", "name": "the Ono road", "pts": [ka_w, [-5900, 2300], on_e], "w": 7.0},
            {"type": "road", "name": "the Nishimura road", "pts": [ka_w, [-5300, -2400], [-6000, -4300], ni_e], "w": 7.0},
            {"type": "road", "name": "the Yasuda road", "pts": [[road_x(-4200), -4200], ya_e], "w": 7.0},
            {"type": "road", "name": "the Yasuda track", "pts": [ya_w, [2300, -4100], [500, -4300]], "w": 6.0},
            {"type": "road", "name": "the Fukuda road", "pts": [[road_x(6400), 6400], fu_e], "w": 7.0},
            {"type": "road", "name": "the Fukuda track", "pts": [fu_w, [2400, 5900], [400, 5600]], "w": 6.0},
            {"type": "road", "name": "the airfield road", "pts": [[12400, 2500], [11900, 1700], [11500, 1100]], "w": 7.0},
            {"type": "river", "name": "the Sakaigawa", "pts": [[-1500, -13200], [-1100, -10200], [-700, -7600], [-1150, -5000], [-800, -2400], [-1000, 300],
                                                              [-750, 3000], [-1150, 5600], [-850, 8600], [-1050, 11400], [-950, 13300]],
             "hw": 20.0, "depth": 4.5, "bank": 150.0},
        ],
        "waypoints": {
            "pad": {"x": 12400.0, "z": 2600.0, "yaw": 90.0, "ground": True, "note": "the forward airfield's TSF pad (the default start)"},
            "start_1": {"x": 12400.0, "z": 2600.0, "role": "start", "yaw": 90.0, "ground": True, "note": "the forward airfield's pad, 12 km behind the line"},
            "front_1": {"x": line_x(-5000) + 250.0, "z": -5000.0, "role": "front", "yaw": 90.0, "line": "a", "note": "the line, south"},
            "front_2": {"x": line_x(0) + 250.0, "z": 0.0, "role": "front", "yaw": 90.0, "line": "a", "note": "the line where the national road crosses it"},
            "front_3": {"x": line_x(5000) + 250.0, "z": 5000.0, "role": "front", "yaw": 90.0, "line": "a", "note": "the line, north"},
            "overwatch_radar": {"x": 2300.0, "z": -2500.0, "role": "overwatch", "yaw": 90.0, "note": "RADAR HILL"},
            "laser_1": {"x": -5200.0, "z": -3300.0, "role": "laser", "note": "knoll: TENJIN"},
            "laser_2": {"x": -7600.0, "z": 900.0, "role": "laser", "note": "knoll: KOJIN"},
            "laser_3": {"x": -5400.0, "z": 3600.0, "role": "laser", "note": "knoll: INARI"},
            "laser_4": {"x": -8600.0, "z": -2900.0, "role": "laser", "note": "knoll: MYOKEN"},
            "beta_1": {"x": -13500.0, "z": 0.0, "role": "beta", "note": "beyond the OGAMI ridge: where they come from"},
            "extract_1": {"x": 2700.0, "z": 900.0, "role": "extract", "note": "back behind the line: the FARP"},
        },
    }
    with open("data/zones/sakaigawa.json", "w", encoding="utf-8", newline="\n") as f:
        json.dump(flip_zone(zone), f, indent=1, ensure_ascii=False)
        f.write("\n")
    with open("data/sorties/zones/sakaigawa.json", "w", encoding="utf-8", newline="\n") as f:
        json.dump(flip_roles(roles()), f, indent=1, ensure_ascii=False)
        f.write("\n")
    print("sakaigawa: towns (nodes/edges) " + ", ".join(stats))


if __name__ == "__main__":
    main()
