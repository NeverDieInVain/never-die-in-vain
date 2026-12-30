#!/usr/bin/env python3
"""HIVE BEACH: HORDE (hive_landing_horde): BEACHHEAD's horde variant on THE HIVE (COAST). Writes data/sorties/hive_landing_horde/
(sortie.json with "base": "hive_landing", its own stage packs, relief.json and other_wing.json copied from the base), the template
data/missions/hive_landing_horde.json, its radio lines (data/radio_lines_horde.json, text only for now), its briefing lines (into
data/briefing_lines.json, by id) and its debug scenes (into data/debug_scenes.json, by id).
Design: docs/missions/hive_horde_design.md (read docs/MISSION_RULES.md first).

  python tools/sortie/gen_hive_horde.py

Built on BEACHHEAD's generated sortie (data/sorties/hive_landing/sortie.json, written by tools/sortie/gen_hive_landing.py): its
mission block (the fleet, the A-6s, the A-10s, the FOB, the convoy's rig frames) read and changed here, never written back. This
never touches data/sorties/hive_landing/ (its generator clears that folder) and never runs gen_hive_landing.py.

The Developer 2026-11-18: "rework the hive mission, try it as Hive Beach: Horde variant. I want the mechanics from the debug horde
scene" (horde_1500_hive_beach_a10).

STAGES (one variant each: the horde's chain is fixed; the grade is still rolled and hidden):
  start   carrier   BEACHHEAD's deck launch and run in (its pack, by the base)
  beach   pitched   THE PITCHED BATTLE: ~1,000 BETA spread over our sector, thinned; columns roll down off the plain; the director
                    keeps it topped up to the budget; the A-6s ashore, the A-10s in later. Ends on thinning (or a time cap)
  deploy  frames    THE BEACH FILLS UP: the landing craft, tanks, IFVs, the guns, the FOB and its reloading frames; a light trickle
  reload  fob       REARM (OPTIONAL): the frames pointed out; advised, not ordered: ends when the flight's rearmed, or the window shuts
  heavy   trench    THE HEAVY LASER-CLASS: two on the crater rim (A1 + A2) firing on the fleet, a Fort-class by them, ordinary
                    Laser-class guarding them; the run up the west trench, pop up between them
  push    gate      THE PUSH TO THE GATE (2026-12-13: BEACHHEAD's push up to the tunnel, as a breather: the mission's as good as won):
                    the apron's Laser-class, the ceiling up and the flight to the drift mouth with the army, its thin guard
                    cleared with the tanks, A-10s and A-6s, then a short light hold while the army digs in
  rtb     fleet     BEACHHEAD's way home (its pack, by the base)
"""
import copy
import math
import json
import os
import random

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
TYPE = "hive_landing_horde"
OUT = os.path.join(ROOT, "data", "sorties", TYPE)
BASE_DIR = os.path.join(ROOT, "data", "sorties", "hive_landing")
BASE = json.load(open(os.path.join(BASE_DIR, "sortie.json"), encoding="utf-8"))
GRADES = ["C", "B", "A", "S"]

# --- the map (deliverables/hive_map/horde/heavy_laser_spots.png; x east, z south, metres) ---
HIVE = [0, 0]
CARRIER = [0, 12600]
BEACH = [0, 8100]
BLUFF = [0, 6500]
LINE_C = [0, 5650]
LASERS = [1600, 3700]  # (the apron's Laser-class: BEACHHEAD's)
LZ2 = [-3500, 4100]  # (the west group: out of the trench's way, BEACHHEAD's (-2300, 3300) sat over it)
GATE = [1735, 2068]  # gate g02, the drift mouth
GATE_POST = [1831, 2183]
GATE_ARCH = [1709, 2037]  # (the mouth's face: 40 m behind the gate's point)
# THE DRIFT MOUTH'S MARK (the Developer 2026-12-14: "make sure the drift mouth has clearer markings for where to go, and clearer
# objectives"): named, and up all the way in, over the arch (Hud.set_goal), on every beat of the push to it; the route named the same.
# Their objectives are the one line, nothing under it (the Developer 2026-12-14: "keep the objective wording but ditch the line under it");
# "show_km" False, or the HUD writes the distance there
GATE_MARK = {"marker": "near", "marker_r": 600.0, "marker_label": "DRIFT MOUTH", "marker_goal": [95.0] + GATE_ARCH, "plan_label": "DRIFT MOUTH"}
PARK = [0, -7500]
FOB = [300, 7840]
FOB_GUARD = [FOB[0] - 150, FOB[1] - 260]
STRAND_W, STRAND_C, STRAND_E = [-1500, 7980], [300, 8030], [1800, 7960]
PLAIN_PTS = [[0, 4500], [-1300, 4700], [1300, 4700], [-600, 3950], [600, 3950]]
APRON_PTS = [[1600, 3450], [1250, 3900], [1950, 3850], [-2300, 3150]]
GATE_PTS = [[1700, 1350], [1150, 1600], [2300, 1600], [1735, 950]]
TUNNELS_PLAIN = [[-1300, 4672], [-200, 4322], [1100, 4672], [1050, 3322], [2200, 3522]]
TUNNELS_GATE = [[1364, 2367], [2164, 2367]]  # (the drift mouth's flanks: in front of the army, not behind it)
A10_LAND = [-650, 7700]
A10_LINE = [-300, 6100]
A10_GATE = [1735, 2850]
A6_POST_W, A6_POST_E = [1250, 3050], [2220, 3050]
A6_FAR_W_POST, A6_FAR_E_POST = [-2000, 6050], [2400, 6050]
# THE A-6s IN THE FIGHT (the Developer 2026-11-21: "have the wadatsumi not stop on the beach and actually move up, aside from a few
# designated to protect the beach head"): a6_w (3) holds the strand, then the FOB; a6_e and a6_gate bound up with the thinning, the
# far beaches' groups a kilometre in; a6_gate up to the line in the deploy
A6_MID_E, A6_MID_G = [-400, 7000], [1300, 7000]  # (60 s: mid-beach)
A6_BLUFF_E, A6_BLUFF_G = [-300, 6400], [1200, 6400]  # (170 s, with the second surge: up on the bluff)
A6_FAR_W_IN, A6_FAR_E_IN = [-4800, 6700], [5200, 6700]  # (120 s: the far beaches' own push)
A6_LINE_G = [700, 5900]  # (the deploy: on the line beside the A-10s)
FORT_SHELL_C, FORT_SHELL_R = [600, 4800], 5200.0
# THE WEST TRENCH (bearing 205, mouth to the bowl): 3.7 km, 120-140 m wide, 15 m deep at the mouth to 170-192 m through the rim
TRENCH_MOUTH = [-1820, 3900]
TRENCH_EXIT = [-420, 900]


def on_trench(k):
    return [int(TRENCH_MOUTH[0] + (TRENCH_EXIT[0] - TRENCH_MOUTH[0]) * k), int(TRENCH_MOUTH[1] + (TRENCH_EXIT[1] - TRENCH_MOUTH[1]) * k)]


TRENCH_MID = on_trench(0.47)  # (-1162, 2490)
TRENCH_UP = on_trench(0.72)  # (-812, 1740): the lead's last trench point, ~300 m short of the pair
# THE HEAVY LASER-CLASS (the default pair, A1 + A2: the rim either side of where the trench cuts it, both see all three carriers
# and the strand). "first": its first charge (s after the raise); a Fort-class by A1 on the rim's south face ("give them a fort
# class near"); "fort_wake": awake once a pilot is within it (the run comes up the trench 450 m east of it)
HL_A1 = [-1219, 1281]
HL_A2 = [-625, 1656]
HL_C = [-922, 1468]  # (between them: "heavy_dead" counts the ones within 900 m of here)
HL_FORT = [-1420, 1800]
HL_RAISE = [{"x": HL_A1[0], "z": HL_A1[1], "first": 14.0, "fort": HL_FORT, "fort_wake": 900.0},
            {"x": HL_A2[0], "z": HL_A2[1], "first": 34.0}]
HEAVY_SHIP = {"cool": 60.0, "hits": 2, "first": True}  # (BEACHHEAD's 50 s: two of them here, the run takes a while)
ARMY_GATE = [1735, 2600]
GATE_AO = [1735, 2500]  # (the battleships' Fort-class within 4 km of here in the push)

MB = {k: v for k, v in BASE["mission"].items()}
# WEAPON CANISTERS BY RADIO (the Developer 2026-11-21: "allow me to order weapon canisters via radio"): the RADIO WHEEL's
# CP > REQUEST SUPPLY (Resupply.request_drop): the fleet's guns put canisters on the caller; two calls a flight, the first after 1 min
MB["resupply"] = dict(MB["resupply"], request={
    "_doc": "HIVE BEACH: HORDE's supply salvo by radio (scripts/resupply.gd request_drop): two a flight, 2 canisters on the caller from the fleet.",
    "max": 2, "min_t": 60.0, "delay": 22.0, "rounds": 2, "sigma": 70.0, "wild": 0.12, "fail": 0.05, "battery": CARRIER, "pack": "", "cp_answer": True})
MUSIC_LANDFALL = ["res://audio/music/landfall.mp3", 0.0, 0.0, 267.0, 0.0, 0.0]
MUSIC_BRASS_STEEL = ["res://audio/music/brass_and_steel.mp3", 0.0, 0.0, 199.4, 0.0, 0.0]  # the Developer 2026-11-21: "dont like the music here, lets come up new track" (Suno, Brass and Steel v2)
MUSIC_HOLD = ["res://audio/music/decisive_final_hit.mp3", 0.0, 0.0, 177.0, -2.4, 6.0]
MUSIC_DREAD = ["res://audio/music/hl_dread.mp3", 0.0, 0.0, 111.0, 0.0, 5.0]  # (111 s: the Lyria dread with three more Lyria sections crossfaded on, the Developer 2026-11-22: "like this track but its a bit short, can lyria do an extended version")
MUSIC_PUSH = ["res://audio/music/break_the_heavens.mp3", 0.0, 0.0, 237.4, -2.0, 3.0]
MUSIC_GATE = ["res://audio/music/were_going_under.mp3", 0.0, 0.0, 222.1, -1.0, 2.0]


def plan(to, speed=130.0, agl=14.0, end="post", via=None):
    d = {"mode": "plan", "to": to, "speed": speed, "agl": agl, "end": end}
    if via:
        d["via"] = via
    return d


def nerves(*which):
    ex = {"a": ["a_02", "a_03"], "b": ["b_02", "b_01"], "c": ["c_02", "c_03"], "e": ["e_02", "e_03"], "f": ["f_02", "f_03"], "h": ["h_02", "h_01"]}
    return {"after": 6.0, "soon": 6.0, "calm": 350.0, "roll": 900.0, "say": [{"ids": ["st_hl_bt_" + i for i in ex[w]]} for w in which]}


# --- THE BETA (MISSION_RULES 3.6: BEACHHEAD's dispersed layout: thin cells ~1 BETA per 60 m, scatter packs in them, "drift" 0;
# the horde's look (the debug scene's columns) as a few loose columns rolling down off the plain, no dense herds) ---
def scatter(group, n, x0, x1, z0, z1, total, mix, seed, r=(80.0, 60.0), avoid=(), **extra):
    rng = random.Random(seed)
    out = []
    left = total
    tries = 0
    while len(out) < n and tries < 5000:
        tries += 1
        x, z = rng.uniform(x0, x1), rng.uniform(z0, z1)
        if any((x - a[0]) ** 2 + (z - a[1]) ** 2 < a[2] ** 2 for a in avoid):
            continue
        if any((x - o["at"][0]) ** 2 + (z - o["at"][1]) ** 2 < 260.0 ** 2 for o in out):
            continue
        k = len(out)
        c = left if k == n - 1 else max(int(total / n * rng.uniform(0.6, 1.4)), 6)
        c = max(min(c, left - 6 * (n - k - 1)), 6)
        left -= c
        f = {"group": group, "at": [int(x), int(z)], "rx": round(r[0] * rng.uniform(0.8, 1.25), 1),
             "rz": round(r[1] * rng.uniform(0.8, 1.25), 1), "count": c, "drift": 0.0, "mix": dict(mix)}
        f.update(extra)
        out.append(f)
    return out


def thin(group, cells, count_each, mix, **extra):
    return [dict({"group": group, "at": list(c[:2]), "rx": float(c[2]), "rz": float(c[3]), "count": count_each, "drift": 0.0,
                  "mix": dict(mix)}, **extra) for c in cells]


MIX = {"tank": 0.74, "warrior": 0.05, "grappler": 0.21}  # (mostly Tank / Grappler / Soldier; the Destroyer-class are the packs')
COL_MIX = {"tank": 0.72, "warrior": 0.06, "grappler": 0.2, "destroyer": 0.02}
LMIX = {"tank": 0.85, "warrior": 0.05, "grappler": 0.1}
# THE PITCHED BATTLE (~1,080 at B in our sector, the strand to the plain's edge, x -3,500..3,500, z 5,300..7,950)
SECTOR = (thin("hh_bluff", [(-1800, 6550, 1000, 480), (1800, 6550, 1000, 480), (0, 6400, 900, 400)], 70, MIX)
          + scatter("hh_bluff", 4, -2800, 2800, 6150, 7000, 120, MIX, 41, r=(110.0, 85.0))
          + thin("hh_strand", [(-1500, 7650, 1100, 320), (1900, 7650, 1100, 320)], 70, MIX)
          + scatter("hh_strand", 3, -2600, 2800, 7400, 7950, 90, MIX, 42, r=(110.0, 85.0))
          + thin("hh_plain", [(-2300, 5800, 1100, 380), (0, 5650, 1000, 380), (2300, 5800, 1100, 380)], 40, MIX)
          + scatter("hh_plain", 3, -3200, 3200, 5300, 6000, 90, MIX, 43, r=(110.0, 85.0)))
# THE SECTOR PACKED TIGHTER (the Developer 2026-12-09: "do 150, pack tighter"): the same BETA, every cell and pack drawn in toward
# the sector's middle by SECTOR_K and its spread with it, so the beach's busiest km^2 goes from ~75-90 to ~150 (measured with
# --beta-dump at hh_beach_battle; the Laser-class apron inland is not part of the sector). 1.0 = the layout as first built.
SECTOR_K = 0.74
SECTOR_MID = (0.0, 6625.0)  # (the sector's middle: x -3,500..3,500, z 5,300..7,950)
for _f in SECTOR:
    _f["at"] = [int(SECTOR_MID[0] + (_f["at"][0] - SECTOR_MID[0]) * SECTOR_K), int(SECTOR_MID[1] + (_f["at"][1] - SECTOR_MID[1]) * SECTOR_K)]
    _f["rx"] = round(float(_f["rx"]) * SECTOR_K, 1)
    _f["rz"] = round(float(_f["rz"]) * SECTOR_K, 1)
# THE EDGES (the Developer 2026-12-09: "can more beta in formation be put on the becah since its cheap, aroudn the edges where player is
# less likely to be", then "join the push slowly, do it"): EDGE_N more in thin cells out on both flanks, past the packed sector (x beyond
# ~3,500, more than 3 km from the beat's waypoint middle (0, 6800), so the NEAREST PACK lead doesn't send the flight there first), as
# masses, not fighting. Each walks in toward the middle of the beach at EDGE_PACE m/s, slowed to a quarter of that once the flight is
# within the swarm's 2.6 km (ENGAGED_ADVANCE), so they close on the fight over the battle. Their own group, "hh_edge": not in the beat's
# THINNED count (that stays the sector's and the columns').
EDGE_N, EDGE_PACE = 496, 4.0
EDGE_CELLS = [(-3600, 7350), (-4200, 6800), (-3800, 6200), (-4100, 5600), (3600, 7350), (4200, 6800), (3800, 6200), (4100, 5600)]
EDGE_TO = (1500.0, 7000.0)  # (each walks at the middle of its own side of the beach: x +-1,500)
EDGES = []
for _x, _z in EDGE_CELLS:
    _tx = EDGE_TO[0] * (1 if _x > 0 else -1)
    _dx, _dz = _tx - _x, EDGE_TO[1] - _z
    EDGES.append({"group": "hh_edge", "at": [_x, _z], "rx": 420.0, "rz": 260.0, "count": EDGE_N // len(EDGE_CELLS), "drift": EDGE_PACE,
                  "heading": round(math.degrees(math.atan2(-_dx, -_dz)), 1), "mix": dict(MIX)})
# THE COLUMNS (the horde scene's look: loose streams rolling down off the plain at the flight; "column" [x, z, length]: its head at
# the formation's place, trailing back up the plain): three awake, rolled on at ~50 s; two more asleep, the second surge at ~170 s
COLS = [{"group": "hh_cols", "at": [x, 4900], "rx": 170.0, "rz": 170.0, "count": 75, "drift": 0.0, "column": [x, 6600, 600.0], "mix": dict(COL_MIX)}
        for x in (-1900, 150, 2100)]
COLS2 = [{"group": "hh_cols2", "at": [x, 4300], "rx": 180.0, "rz": 180.0, "count": 90, "drift": 0.0, "column": [x, 6600, 650.0], "asleep": True,
          "mix": dict(COL_MIX)} for x in (-1000, 1200)]
# (the beach's own Laser-class: six small packs over the bluff top and behind it, lurking till the fight starts)
BEACH_LASERS = [dict(f, lasers=2 + i % 2, laser_spread=40.0, asleep=True, lurk=True)
                for i, f in enumerate(scatter("beach_l", 6, -3100, 3100, 5200, 7000, 84, LMIX, 44, r=(60.0, 45.0)))]
# THE WEST TRENCH: small packs along its floor, asleep till the Heavy Laser-class come up (something to fly through, not a wall)
TRENCH = [{"group": "hh_trench", "at": on_trench(k), "rx": 60.0, "rz": 45.0, "count": c, "drift": 0.0, "asleep": True, "mix": dict(LMIX)}
          for k, c in ((0.12, 30), (0.3, 26), (0.48, 30), (0.62, 24))]
# THE GUARD: ordinary Laser-class round the pair, lurking (unseen, harmless) till the flight comes up out of the trench
HL_GUARD = [{"group": "hl_guard", "at": at, "rx": 55.0, "rz": 45.0, "count": n, "lasers": nl, "laser_spread": 45.0, "asleep": True, "lurk": True,
             "drift": 0.0, "mix": dict(LMIX)}
            for at, n, nl in (([-1560, 1480], 22, 3), ([-950, 1120], 20, 2), ([-330, 1760], 22, 3), ([-1150, 1950], 18, 2))]
# THE GATE'S GUARD (the Developer 2026-12-13: "just start a push up to the tunnel like in the non-horde version of the hive beach map ... by
# this point the mission would be considered more or less won so the last bit is a bit of a breather"): ~300 spread thin before the
# drift mouth, mostly Tank-class, no Destroyer-class and no Laser-class; asleep till the push begins. (Up as the flight got there, they
# were inside Swarm.clear_spot's no-pop-in range: put ~1 km away, standing there, and TAKE THE DRIFT MOUTH had nobody at it: 1 of 190
# down after a minute; found 2026-12-14. Woken at the start of every push beat, so a restart at any of them has them too: once up, a no-op.)
GATE_MIX = {"tank": 0.86, "warrior": 0.05, "grappler": 0.09}
GUARD = scatter("gate", 6, 1250, 2250, 1950, 2600, 300, GATE_MIX, 45, r=(115.0, 85.0), asleep=True)
FAR_FORMS = [{"group": "far_w", "at": [-5200, 7100], "rx": 600.0, "rz": 220.0, "count": 80, "drift": 0.0, "mix": dict(LMIX)},
             {"group": "far_e", "at": [5600, 7150], "rx": 600.0, "rz": 220.0, "count": 80, "drift": 0.0, "mix": dict(LMIX)}]
APRON = {"group": "apron", "at": LASERS, "rx": 160.0, "rz": 110.0, "count": 90, "lasers": 8, "laser_spread": 70.0, "asleep": True, "lurk": True,
         "drift": 0.0, "mix": dict(LMIX)}
LZ = {"group": "lz", "at": LZ2, "rx": 140.0, "rz": 100.0, "count": 70, "lasers": 6, "laser_spread": 60.0, "asleep": True, "lurk": True,
      "drift": 0.0, "mix": dict(LMIX)}

# --- THE FORT-CLASS: BEACHHEAD's far and front ones (asleep, wake_r), less the three by the trench's run; the pair's guard comes
# with heavy_raise (the push's three, out of the Hive at the army, went 2026-12-13 with the Fort-class objective) ---
FORTS_FAR = [{"x": -4300, "z": 1300, "wake_r": 700.0}, {"x": 4700, "z": 900, "wake_r": 700.0}, {"x": -2700, "z": -1900, "wake_r": 700.0},
             {"x": 2900, "z": -2300, "wake_r": 700.0}, {"x": -6600, "z": 3900, "wake_r": 700.0}, {"x": 7100, "z": 3600, "wake_r": 700.0}]
FORTS_FRONT = [{"x": x, "z": z, "wake_r": 1600.0} for x, z in
               [(-2800, 6200), (-3700, 6900), (-3700, 4400), (-2500, 5000), (500, 4900), (2600, 4600), (3600, 5300), (4800, 4600),
                (2700, 6100), (1100, 5700), (-1200, 5600), (4600, 3400), (3600, 6800)]]

# --- THE LANDING FORCE (BEACHHEAD's groups, by name, from its armour / guns waves; no engineers: no drift mouth to mark) ---
ALB = MB["allies_later"]


def pick(wave, names):
    return [copy.deepcopy(g) for g in ALB[wave] if g.get("name") in names]


WAVES = {"hh_wave1": pick("armour_wave1", ["lf_tanks_1", "lf_ifv_1"]),
         "hh_wave2": pick("armour_wave2", ["lf_tanks_2", "lf_ifv_2", "lf_tanks_3"]),
         "hh_wave3": pick("guns_wave3", ["lf_guns", "lf_trucks", "lf_rockets", "lf_spg"])}
BEACHES = [[-1500, 7980], [1800, 7960], [300, 8030], [-600, 8000], [1000, 8020]]
CRAFT_ETA = {"hh_wave1": 60.0, "hh_wave2": 85.0, "hh_wave3": 110.0}
craft = {k: {"beach": [BEACHES[(i + j) % len(BEACHES)] for i in range(len(g))], "eta": CRAFT_ETA[k]} for j, (k, g) in enumerate(WAVES.items())}
craft["fob"] = copy.deepcopy(MB["landing_craft"]["waves"]["fob"])
craft["fob"]["eta"] = 45.0
allies_later = {"a6": ALB["a6"], "a6_far": ALB["a6_far"], "a10": ALB["a10"], "fob": ALB["fob"]}
allies_later.update(WAVES)

mission = copy.deepcopy({k: v for k, v in MB.items() if k not in ("formations", "allies_later", "landing_craft", "forts", "heavy_ship", "heavy_lasers", "steps", "params", "_formations_doc")})
mission.update({
    "steps": ["OFF THE CARRIER", "THE PITCHED BATTLE", "THE BEACH FILLS UP", "REARM (OPTIONAL)", "THE HEAVY LASER-CLASS", "THE PUSH TO THE GATE", "BACK TO THE SHIP"],
    "params": [["FLIGHT", "Taka Flight: eight TSF in two elements of four (Taka 1-4, Taka 5-8), off the carrier"],
               ["PROPELLANT", "One tank to the beach. The FOB's reloading frames go up on the strand once it's secure: rearm there if you can"],
               ["CHAFF", "1 load per pilot (Y)"]],
    "_formations_doc": "HIVE BEACH: HORDE (tools/sortie/gen_hive_horde.py): THE PITCHED BATTLE's ~1,000 spread over our sector (hh_bluff, "
                       "hh_strand, hh_plain thin cells and packs; hh_cols rolling down off the plain, hh_cols2 the second surge, beach_l the "
                       "beach's Laser-class); the apron's and the west group's Laser-class; the west trench's packs (hh_trench); the Heavy "
                       "Laser-class's guard (hl_guard); the drift mouth's thin guard (gate); the far beaches' (far_w, far_e).",
    "formations": [APRON, LZ] + SECTOR + EDGES + COLS + COLS2 + BEACH_LASERS + TRENCH + HL_GUARD + GUARD + FAR_FORMS,
    "allies_later": allies_later,
    "landing_craft": {"from": CARRIER, "speed": 14.0, "waves": craft},
    "heavy_ship": HEAVY_SHIP,
    # THE ORBITAL DIVERS (the Developer 2026-12-13: "if shiden is wiped out and the players squad loses 2 or more TSFs, there is
    # reinforcements in the form of a UN orbital diver squad, 4 Aces"): scripts/orbital_divers.gd, data/orbital_divers.json
    "reinforce": {"kind": "orbital", "own_lost": 2, "stages": ["beach", "deploy", "reload", "heavy", "push"]},
    "heavy_lasers": [],
    "forts": FORTS_FAR + FORTS_FRONT,
})

# --- THE DIRECTOR: BEACHHEAD's pool and stream, its paces replaced (the map's awake BETA held at the budget: max_total) ---
director = copy.deepcopy(BASE["director"])
director["_doc"] = ("HIVE BEACH: HORDE's director (scripts/wave_director.gd): BEACHHEAD's pool parked beyond the Hive and its loose stream out "
                    "of the tunnels, every pace held at the map's awake budget (max_total ~1,450, the LASERJAGD: HORDE measure).")
director["pace"] = {
    # (the run in: BEACHHEAD's drift, at the horde's budget)
    "drift": {"stream": {"every": [8.0, 14.0], "max_alive": 600, "max_total": 1450}, "waves": 0, "toward": "line", "from": "tunnels", "tunnels": TUNNELS_PLAIN},
    # THE PITCHED BATTLE: the stream tops the beach up off the plain while it's thinned (held at 1,450 awake); two bursts
    "hh_beach": {"stream": {"every": [7.0, 12.0], "max_alive": 700, "max_total": 1450}, "max_total": 1450, "first": 120.0, "every": 120.0, "waves": 2,
                 "max_alive": 1000, "toward": "line", "from": "tunnels", "tunnels": TUNNELS_PLAIN, "arrive": [1800.0, 2300.0], "ramp": [0, 1],
                 "charge": 22.0, "charge_to": 500.0, "calls": {}},
    # (the beach filling up, the rearm: a light trickle at the line to keep the line posts busy)
    "hh_trickle": {"stream": {"every": [14.0, 20.0], "max_alive": 250, "max_total": 1300}, "waves": 0, "toward": "line", "from": "tunnels", "tunnels": TUNNELS_PLAIN},
    # (the Heavy Laser-class: the army holds the line against a trickle while the flight's away)
    "hh_heavy": {"stream": {"every": [12.0, 18.0], "max_alive": 300, "max_total": 1300}, "waves": 0, "toward": "line", "from": "tunnels", "tunnels": TUNNELS_PLAIN},
    # THE PUSH, a breather (the Developer 2026-12-13): a light stream out of the gate's tunnels at the army, no wave and no rampage pack
    "hh_push": {"stream": {"every": [16.0, 24.0], "max_alive": 200, "max_total": 1300}, "waves": 0, "toward": "hold", "from": "tunnels", "tunnels": TUNNELS_GATE},
}
director["packs"]["pace"] = {"drift": {"first": 40.0, "every": 80.0, "most": 2, "order": ["rampage"]},
                             "hh_beach": {"first": 60.0, "every": 75.0, "most": 3, "order": ["rampage"]}}
director["hold"] = ARMY_GATE  # (the push's streams roll on the army before the drift mouth, not the empty gate)
director["line"] = LINE_C

HOLD_T = {"C": 60.0, "B": 75.0, "A": 75.0, "S": 90.0}  # (shorter than MISSION_RULES 4.1: the last stretch is a breather, the Developer 2026-12-13)
SETPIECE = {"pace": "hh_beach", "after": 150.0, "toward": "line", "line": "st_hl_cp_dd", "ln": "st_hl_01_dd", "count": 12, "destroyers": 12, "rx": 180.0, "rz": 45.0}


def grade(g):
    bg = BASE["grades"][g]
    return {"allowed": True, "tier": bg["tier"],
            "desc": "HIVE BEACH: HORDE: the pitched battle on the beach, the landing, the Heavy Laser-class up the west trench, the push to the gate.",
            "weights": {"start": {"carrier": 1}, "beach": {"pitched": 1}, "deploy": {"frames": 1}, "reload": {"fob": 1}, "heavy": {"trench": 1},
                        "push": {"gate": 1}, "rtb": {"fleet": 1}},
            # (the horde at the budget: the grades set the count only a little, as LASERJAGD: HORDE's)
            "beta": {"count": {"C": 0.9, "B": 1.0, "A": 1.05, "S": 1.08}[g], "speed": 1.0, "assault": 1.0},
            "director": dict({"tiers": bg["director"]["tiers"]}, **({"setpiece": SETPIECE} if g in ("A", "S") else {})),
            "hold_timer": {"hh_gate_hold": HOLD_T[g]}}


# --- THE STAGES ---
beach_pitched = {
    "stage": "beach", "id": "pitched", "name": "THE PITCHED BATTLE",
    "about": "About a thousand BETA spread over our sector, the strand to the plain's edge, more rolling down off the plain in columns: a "
             "thinning operation, a pitched battle. The A-6s ashore at the start, the A-10s in a couple of minutes later.",
    "entry": {"mode": "any"}, "exit": {"mode": "any", "at": BLUFF},
    "facts": [{"en": "OBJECTIVE: THIN OUT THE BETA ON THE BEACH", "ja": "目標：海岸のBETAを間引け", "when": "brief"}],
    "beats": [
        {"id": "hh_beach", "objective": "THE PITCHED BATTLE - THIN THEM OUT", "key": "PICK THEM OFF - KEEP MOVING",
         "waypoint": "near:*", "near_c": [0, 6800], "near_r": 3000.0, "plan_label": "NEAREST PACK", "pilot": "fight",
         "start": BEACH, "start_heading": BLUFF, "lead": plan("@waypoint", speed=110.0, agl=14.0), "director": "hh_beach",
         "cues": [[0.0, "unlurk", "apron"], [0.0, "unlurk", "lz"], [0.0, "unlurk", "beach_l"], [0.0, "wake", "beach_l"],
                  [0.3, "say", "st_hh_cp_horde"], ["+0.4", "say", "st_hh_01_beach"],
                  [50.0, "advance", "hh_cols", "flight", 12.0],  # (the columns roll down off the plain at the flight)
                  [55.0, "say", "st_hh_02_columns"], ["+0.3", "say", "st_hh_03_columns"],
                  [60.0, "ally_order", "a6_e", "go", A6_MID_E], [60.0, "ally_order", "a6_gate", "go", A6_MID_G],
                  [120.0, "ally_order", "a6_far_w", "go", A6_FAR_W_IN], [120.0, "ally_order", "a6_far_e", "go", A6_FAR_E_IN],
                  [170.0, "ally_order", "a6_e", "go", A6_BLUFF_E], [170.0, "ally_order", "a6_gate", "go", A6_BLUFF_G],
                  [100.0, "ally_order", "a10", "go", A10_LAND], [101.0, "say", "st_hh_cf_a10"],  # (the A-10s off their carrier's deck, ~2 min in)
                  [170.0, "wake", "hh_cols2"], [170.0, "advance", "hh_cols2", "flight", 12.0, 2400.0],  # (the second surge)
                  [172.0, "say", "st_hh_cp_surge"],
                  [173.0, "music_after"] + MUSIC_BRASS_STEEL],  # (after Burn the Horizon's end)
         # THINNED: the beach's own (the columns' first three in) down to 30 %, or 1,100 BETA down, or 7 min
         "until": {"cleared": [["hh_bluff", "hh_strand", "hh_plain", "hh_cols"], 0.3], "kills": 1100, "t": 420.0}, "next": "hh_secure"},
        {"id": "hh_secure", "director": "hh_trickle", "objective": "BEACH SECURE", "key": "FINISH WHAT'S LEFT ON THE STRAND",
         "waypoint": "near:*", "near_c": [0, 7200], "near_r": 1600.0, "plan_label": "NEAREST PACK", "pilot": "fight",
         "start": BLUFF, "start_heading": LINE_C, "lead": plan("@waypoint", speed=110.0, agl=14.0),
         "cues": [[0.0, "fleet_aim", PLAIN_PTS], [0.3, "say_exit", {"t": "st_hh_cp_secure_t", "": "st_hh_cp_secure"}], ["+0.4", "say", "st_hh_01_secure"],
                  [1.0, "mop_up", ["hh_strand"], 8.0]],
         "until": {"cues": 0.5, "t": 25.0}, "next": "@next"},
    ],
}

deploy_frames = {
    "stage": "deploy", "id": "frames", "name": "THE BEACH FILLS UP",
    "about": "The landing craft run in: tanks and IFVs, then the guns and the trucks; the FOB's craft with the reloading frames' rig "
             "trucks, up to their stands on the strand. A light trickle off the plain at the line meanwhile.",
    "entry": {"mode": "any"}, "exit": {"mode": "any", "at": LINE_C},
    "facts": [{"en": "THEN: COVER THE LANDING FORCE COMING ASHORE", "ja": "次に：上陸部隊の揚陸を援護せよ", "when": "brief"}],
    "beats": [
        {"id": "hh_deploy", "lulls": nerves("a", "b"), "director": "hh_trickle", "objective": "COVER THE LANDING",
         "key": "HOLD THE LINE - KILL WHAT COMES DOWN",
         "waypoint": "near:*", "near_c": LINE_C, "near_r": 2200.0, "plan_label": "NEAREST PACK", "pilot": "fight",
         "start": BLUFF, "start_heading": LINE_C, "lead": plan("@waypoint", speed=110.0, agl=14.0),
         "cues": [[0.0, "music"] + MUSIC_HOLD, [0.0, "front_life", True], [0.0, "ally_order", "a10", "go", A10_LINE],
                  [0.3, "say", "st_hh_cp_deploy"],
                  [0.5, "craft_run", "hh_wave1"], [1.0, "craft_run", "fob"], [1.5, "craft_run", "hh_wave2"], [2.0, "craft_run", "hh_wave3"],
                  [8.0, "ally_order", "a6_w", "go", FOB_GUARD], [8.0, "ally_order", "a6_e", "go", A6_POST_W],
                  [8.0, "ally_order", "a6_gate", "go", A6_LINE_G],
                  [48.0, "convoy_call"],  # (the rig trucks off the FOB's craft, up to their stands)
                  [70.0, "say", "st_hh_02_tanks"], ["+0.3", "say", "st_hh_03_tanks"],
                  [90.0, "ally_order", "a6_far_w", "go", A6_FAR_W_POST], [90.0, "ally_order", "a6_far_e", "go", A6_FAR_E_POST],
                  [125.0, "say", "st_hh_cf_frames"]],
         "until": {"cues": 1.0, "t": 150.0}, "next": "@next"},
    ],
}

reload_fob = {
    "stage": "reload", "id": "fob", "name": "REARM (OPTIONAL)",
    "about": "The FOB's reloading frames are pointed out: not mandatory but advisable. The flight's AI rearms there; the window lasts till "
             "the Heavy Laser-class come up.",
    "entry": {"mode": "any"}, "exit": {"mode": "any", "at": FOB},
    "facts": [{"en": "REARM AT THE FOB'S FRAMES IF YOU CAN (ADVISED)", "ja": "可能ならFOBの補給フレームで再装備せよ（推奨）", "when": "brief"}],
    "beats": [
        {"id": "hh_reload", "lulls": nerves("c", "e"), "director": "hh_trickle", "objective": "REARM AT THE FOB (OPTIONAL)",
         "key": "THE FRAMES ON THE STRAND - USE A BAY",
         "waypoint": FOB, "marker": "near", "marker_r": 150.0, "marker_label": "THE FOB", "pilot": "follow",
         "start": LINE_C, "start_heading": FOB, "lead": plan([FOB[0], FOB[1] - 180], speed=120.0, agl=12.0),
         "cues": [[0.0, "music_out", 10.0], [0.3, "say", "st_hh_cp_reload"], ["+0.4", "say", "st_hh_01_reload"], [12.0, "frame_all"]],
         "until": {"flight_rearmed": True, "fob_lost": "hh_reload_done", "t": 120.0}, "next": "hh_reload_done"},
        {"id": "hh_reload_done", "director": "hh_trickle", "objective": "FORM ON TAKA-1", "key": "FOLLOW TAKA-1",
         "waypoint": FOB, "pilot": "follow", "start": FOB, "start_heading": LINE_C, "lead": plan([FOB[0], FOB[1] - 180], speed=120.0, agl=12.0),
         "cues": [[0.0, "frame_all", False]],
         "until": {"cues": 0.5, "t": 5.0}, "next": "@next"},
    ],
}

heavy_trench = {
    "stage": "heavy", "id": "trench", "name": "THE HEAVY LASER-CLASS",
    "about": "Two Heavy Laser-class come up on the crater rim (A1, A2) and fire on the fleet; a Fort-class by them, ordinary Laser-class "
             "guarding them. The run: the strand, the bluff, up the west trench, pop up between them. Kill them before they sink the fleet.",
    "entry": {"mode": "any"}, "exit": {"mode": "any", "at": HL_C},
    "points": {"trench_mouth": TRENCH_MOUTH, "trench_mid": TRENCH_MID, "trench_up": TRENCH_UP, "hl_site": HL_C},
    "facts": [{"en": "THEN: WHATEVER COMES OUT OF THE HIVE AT THE FLEET", "ja": "次に：ハイヴから艦隊を狙うものに対処せよ", "when": "brief"}],
    "beats": [
        {"id": "hh_heavy_alarm", "director": "hh_heavy", "objective": "THE ARMY HAS THE LINE", "key": "FOLLOW TAKA-1",
         "waypoint": FOB, "pilot": "follow", "start": FOB, "start_heading": [-1600, 7700], "lead": plan([-600, 7600], speed=110.0, agl=12.0),
         "cues": [[0.0, "heavy_raise", HL_RAISE], [0.0, "wake", "hh_trench"], [0.0, "music_out", 4.0],
                  [2.0, "fleet_forts", FORT_SHELL_C, FORT_SHELL_R, 0.3],
                  [16.0, "urgent", "st_hh_cf_ship_hit"], [17.0, "objective", "HEAVY LASER-CLASS ON THE FLEET", "STAY LOW"],
                  ["+0.4", "urgent", "st_hh_cp_heavy"]],
         "until": {"cues": 0.5, "t": 45.0}, "next": "hh_trench"},
        # THE RUN (the Developer: "a flight through the trench"): the lead's plan down the strand, along the bluff and up the trench;
        # the fleet's AL rounds over the plain's Laser-class to cover the way to its mouth
        {"id": "hh_trench", "director": "hh_heavy", "objective": "THE WEST TRENCH - STAY IN IT", "key": "FOLLOW TAKA-1 - NOE - DON'T CLIMB",
         "waypoint": "trench_up", "plan_label": "THE WEST TRENCH", "pilot": "follow", "start": FOB, "start_heading": TRENCH_MOUTH,
         "lead": plan(TRENCH_UP, speed=140.0, agl=10.0, end="through", via=[[-1600, 7700], [-1750, 6500], [-1850, 5000], TRENCH_MOUTH, TRENCH_MID]),
         "cues": [[0.0, "music"] + MUSIC_DREAD, [0.3, "say", "st_hh_cp_trench"], ["+0.4", "say", "st_hh_01_trench"],
                  [6.0, "al_rounds", LZ2, 450.0, 3, 0.0], [6.0, "al_rounds", LASERS, 450.0, 3, 0.0], [7.0, "say", "st_hh_cf_al"],
                  [40.0, "say", "st_hh_02_trench"], ["+0.3", "say", "st_hh_03_trench"],
                  [75.0, "urgent", "st_hh_cf_sinking"], [76.0, "objective", "THE WEST TRENCH - HURRY", "THE SHIPS ARE GOING DOWN"]],
         "until": {"arrive": 500.0, "heavy_dead": HL_C, "t": 160.0}, "next": "hh_heavy_kill"},  # (heavy_dead: both killed from out of the trench, the run is over: the Developer's playtest 2026-11-21, "i killed both HL but didnt go in trench, bugged")
        {"id": "hh_heavy_kill", "director": "hh_heavy", "objective": "KILL BOTH HEAVY LASER-CLASS",
         "key": "SHOOT THE EYE - WATCH THE GUARD",
         "waypoint": "hl_site", "marker": "near", "marker_r": 450.0, "marker_label": "HEAVY LASER-CLASS", "pilot": "fight",
         "start": "trench_up", "start_heading": "hl_site", "lead": plan(HL_C, speed=110.0, agl=14.0),
         "cues": [[0.0, "unlurk", "hl_guard"], [0.0, "wake", "hl_guard"],
                  [0.0, "ally_order", "a6_gate", "go", [900, 4800]], [0.0, "ally_order", "a6_e", "go", [200, 5000]],  # (slow walkers: off early, to be at the gate with the push)
                  [0.3, "urgent", "st_hh_cp_guards"],
                  [50.0, "urgent", "st_hh_cf_sinking2"], [51.0, "objective", "KILL THE HEAVY LASER-CLASS - NOW", "THE SHIPS ARE GOING DOWN"],
                  [120.0, "urgent", "st_hh_cp_hurry"], [121.0, "objective", "KILL THE HEAVY LASER-CLASS - NOW", "THE FLEET CAN'T TAKE MUCH MORE"]],
         "until": {"heavy_dead": HL_C, "t": 300.0}, "next": "hh_heavy_done"},
        {"id": "hh_heavy_done", "lulls": nerves("f"), "director": "hh_heavy", "objective": "BOTH DOWN - BACK TO THE ARMY", "key": "FOLLOW TAKA-1",
         "waypoint": LINE_C, "pilot": "follow", "start": HL_C, "start_heading": LASERS, "lead": plan([0, 4800], speed=130.0, agl=10.0),
         "cues": [[0.0, "heavy_kill_rest", ""],  # (a timeout: the fleet's guns finish the last one: the mission moves on)
                  # THE ARMY'S OFF FOR THE GATE, the A-10s with it, full again (4 km of it: up there by the time the flight is)
                  [0.0, "ally_rearm", "a10"], [0.0, "ally_rearm", "a6_w"], [0.0, "ally_rearm", "a6_e"], [0.0, "ally_rearm", "a6_gate"],
                  [0.0, "ally_order", "lf_tanks_1", "go", [1300, 4000]], [0.0, "ally_order", "lf_ifv_1", "go", [1450, 4150]],
                  [0.0, "ally_order", "lf_tanks_2", "go", [1900, 4000]], [0.0, "ally_order", "lf_ifv_2", "go", [1750, 4150]],
                  [0.0, "ally_order", "lf_tanks_3", "go", [700, 4300]], [0.0, "ally_order", "a10", "go", [1600, 4250]],
                  [0.3, "say_exit", {"t": "st_hh_cp_heavy_late", "": "st_hh_cp_heavy_dead"}], ["+0.4", "say", "st_hh_01_heavy_dead"]],
         "until": {"cues": 0.5, "t": 30.0}, "next": "@next"},
    ],
}

push_gate = {
    "stage": "push", "id": "gate", "name": "THE PUSH TO THE GATE",
    "about": "BEACHHEAD's push up to the tunnel, as a breather: with the Heavy Laser-class down the battle is as good as won. The apron's last "
             "Laser-class, the ceiling up and straight to the drift mouth (gate g02) beside the army, its thin guard cleared with the tanks, "
             "the A-10s and the A-6s, then a short light hold while the army digs in.",
    "entry": {"mode": "any"}, "exit": {"mode": "any", "at": GATE},
    "facts": [{"en": "THEN: SUPPORT THE ARMY'S PUSH TO THE DRIFT MOUTH", "ja": "次に：陸軍の門への前進を支援せよ", "when": "brief"}],
    "beats": [
        # (none left already: straight on. The fleet's shells finish the rest from 75 s in: it can't drag out)
        {"id": "hh_push_lasers", "lulls": nerves("e", "c"), "director": "hh_push", "objective": "KILL THE APRON'S LASER-CLASS",
         "key": "STAY LOW - USE THE GROUND - CHAFF (Y)",
         "waypoint": LASERS, "marker": "near", "marker_r": 600.0, "marker_label": "LASER-CLASS", "pilot": "fight",
         "start": [0, 4800], "start_heading": LASERS, "lead": plan(LASERS, speed=110.0, agl=10.0),
         "cues": [[0.0, "wake", "apron"], [0.0, "wake", "gate"], [0.0, "music"] + MUSIC_PUSH, [0.0, "fleet_aim", APRON_PTS],
                  [0.3, "say", "st_hh_cp_push"], ["+0.4", "say", "st_hh_01_push"],
                  [75.0, "mop_up", ["apron", "lz"], 10.0]],
         "until": {"lasers_dead": "apron", "t": 95.0}, "next": "hh_push_lift"},
        # THE CEILING'S UP (BEACHHEAD's push_lift): up off the deck and straight for the gate, the army and its A-10s beside the flight
        {"id": "hh_push_lift", "lulls": nerves("h"), "director": "hh_push", "objective": "BOOST TO THE DRIFT MOUTH", "show_km": False,
         "waypoint": GATE, **GATE_MARK, "pilot": "follow", "start": LASERS, "start_heading": GATE, "lead": plan(GATE, speed=150.0, agl=40.0, end="through"),
         "cues": [[0.0, "wake", "gate"], [0.0, "mop_up", ["apron", "lz", "hl_guard", "beach_l"], 12.0], [0.0, "fleet_forts", GATE_AO, 4000.0, 0.85], [0.0, "fleet_aim", GATE_PTS],
                  [0.0, "ally_order", "lf_tanks_1", "go", [1350, 2950]], [0.0, "ally_order", "lf_tanks_2", "go", [2120, 2950]],
                  [0.0, "ally_order", "lf_ifv_1", "go", [1500, 3050]], [0.0, "ally_order", "lf_ifv_2", "go", [1970, 3050]],
                  [0.0, "ally_order", "lf_tanks_3", "go", [1735, 3150]], [0.0, "ally_order", "a10", "go", A10_GATE],
                  [0.0, "ally_order", "a6_e", "go", A6_POST_W], [0.0, "ally_order", "a6_gate", "go", A6_POST_E],
                  [0.3, "say", "st_hl_cp_ceiling"], ["+0.3", "say", "st_hl_02_ceiling"], ["+0.4", "say", "st_hl_01_jump"]],
         "until": {"arrive": 900.0, "t": 60.0}, "next": "hh_push_gate"},
        # THE DRIFT MOUTH TAKEN: its thin guard, everyone on it
        {"id": "hh_push_gate", "director": "hh_push", "objective": "KILL THE BETA AT THE DRIFT MOUTH", "show_km": False,
         "waypoint": GATE, **GATE_MARK, "tally_cleared": True, "pilot": "fight",
         "start": LASERS, "start_heading": GATE, "lead": plan(GATE_POST, speed=110.0, agl=14.0),
         "cues": [[0.0, "ally_order", "lf_tanks_1", "go", [1350, 2650]], [0.0, "ally_order", "lf_tanks_2", "go", [2120, 2650]],
                  [0.0, "ally_order", "lf_ifv_1", "go", [1500, 2750]], [0.0, "ally_order", "lf_ifv_2", "go", [1970, 2750]],
                  [0.0, "wake", "gate"], [25.0, "say", "st_hh_cf_forts"]],
         "until": {"cleared": ["gate", 0.35], "t": 140.0}, "next": "hh_gate_hold"},
        {"id": "hh_gate_hold", "lulls": nerves("f"), "director": "hh_push", "objective": "HOLD THE DRIFT MOUTH", "show_km": False,
         "waypoint": GATE, **GATE_MARK, "pilot": "fight",
         "start": GATE, "start_heading": HIVE, "lead": plan(GATE_POST), "timer": 150.0, "timer_calls": {},
         "cues": [[0.0, "music"] + MUSIC_GATE, [0.0, "mop_up", ["gate"], 20.0],
                  [0.3, "say", "st_hh_cp_gate_hold"], ["+0.4", "say", "st_hh_01_gate"],
                  [1.0, "ally_order", "lf_ifv_1", "go", [1500, 2420]], [1.0, "ally_order", "lf_ifv_2", "go", [1970, 2420]],
                  [1.0, "ally_order", "lf_tanks_3", "go", [1735, 2800]],
                  [10.0, "relief", GATE, LINE_C, "gate_hold"],
                  [30.0, "say", "st_hl_02_gate_look"], ["+0.3", "say", "st_hl_03_gate_look"]],
         "until": {"timer": True}, "next": "hh_done"},
        {"id": "hh_done", "objective": "THE DRIFT MOUTH IS OURS", "key": "FOLLOW TAKA-1",
         "waypoint": GATE, "pilot": "follow", "start": GATE, "start_heading": CARRIER, "lead": plan(GATE_POST),
         "cues": [[0.0, "hunt_done"], [0.0, "mark_end", "S"], [0.3, "say", "st_hh_cp_done"], ["+0.4", "say", "st_hh_01_done"], [5.0, "music_out", 8.0]],
         "until": {"cues": 0.5, "t": 25.0}, "next": "@next"},
    ],
}

sortie = {
    "_doc": "HIVE BEACH: HORDE (docs/missions/hive_horde_design.md): BEACHHEAD's horde variant on THE HIVE (COAST), built on it (\"base\": "
            "hive_landing: its start and rtb packs, story, front life, grade roll). Written by tools/sortie/gen_hive_horde.py: edit that and re-run it.",
    "id": TYPE,
    "base": "hive_landing",
    "stages": [
        {"id": "start", "name": "OFF THE CARRIER", "variants": ["carrier"]},
        {"id": "beach", "name": "THE PITCHED BATTLE", "variants": ["pitched"]},
        {"id": "deploy", "name": "THE BEACH FILLS UP", "variants": ["frames"]},
        {"id": "reload", "name": "REARM (OPTIONAL)", "variants": ["fob"]},
        {"id": "heavy", "name": "THE HEAVY LASER-CLASS", "variants": ["trench"]},
        {"id": "push", "name": "THE PUSH TO THE GATE", "variants": ["gate"]},
        {"id": "rtb", "name": "BACK TO THE SHIP", "variants": ["fleet"]},
    ],
    "abort_stages": ["start", "beach", "deploy", "reload", "heavy", "push"],
    "objective": {"kind": "hold", "group": "apron", "_doc": "Done when the drift mouth is held with the army (the cue hunt_done)."},
    "story": {"debrief_title": "HIVE BEACH: HORDE"},
    "mission": mission,
    "director": director,
    # THE BIGGER HORDE, a trial, off (the Developer 2026-12-14: 3,000-4,000 awake, timed against now): beta:big in a roll (SortieGen._beta_trial);
    # the drift mouth's guard stays as it is (the last stretch is meant as a breather, and its objective counts them)
    "beta_trials": {"big": {"k": 2.2, "keep": ["gate"]}},
    "grades": dict({"order": GRADES, "default": "B"}, **{g: grade(g) for g in GRADES}),
    "briefing_open": [
        {"line": "hl_b_open", "title": "HIVE BEACH: HORDE", "cam": {"fit": [HIVE, CARRIER], "pad": 1500}, "params": ["FLIGHT"],
         "do": [{"t": "mark", "at": HIVE, "kind": "x", "col": "red", "label": "THE HIVE", "keep": True},
                {"t": "area", "id": "hive", "at": HIVE, "r": 1800, "label": "THE HIVE", "col": "red", "delay": 0.8, "keep": True}]},
        {"line": "hl_b_launch", "title": "THE FLEET - YOU LAUNCH FROM THE CARRIER", "cam": {"fit": [CARRIER, BEACH], "pad": 1200},
         "do": [{"t": "mark", "at": CARRIER, "kind": "base", "label": "THE CARRIER", "keep": True},
                {"t": "route", "id": "run_in", "pts": [[0, 11700], BEACH, BLUFF], "col": "cyan", "dashed": True, "label": "THE RUN IN: ON THE WATER",
                 "label_at": 0, "delay": 1.0, "secs": 2.0}]},
        {"line": "hh_b_horde", "title": "THE BEACH - A PITCHED BATTLE", "cam": {"fit": [[-3500, 7900], [3500, 5300]], "pad": 700},
         "do": [{"t": "area", "id": "horde", "at": [0, 6600], "r": 2600, "label": "ABOUT A THOUSAND BETA", "col": "red", "delay": 0.6}]},
        {"line": "hh_b_frames", "title": "THE LANDING - THE FOB'S FRAMES", "cam": {"fit": [FOB, LINE_C], "pad": 900}, "params": ["PROPELLANT"],
         "do": [{"t": "mark", "at": FOB, "kind": "cp", "label": "THE FOB (REARM)", "delay": 0.6}]},
        {"line": "hh_b_heavy", "title": "IF ANYTHING GOES FOR THE FLEET", "cam": {"fit": [HL_C, [-1820, 6500]], "pad": 900},
         "do": [{"t": "route", "id": "trench", "pts": [[-1750, 6500], TRENCH_MOUTH, TRENCH_MID, TRENCH_UP], "col": "cyan", "dashed": True,
                 "label": "THE WEST TRENCH", "label_at": 1, "delay": 0.8, "secs": 2.0}]},
        {"line": "hh_b_push", "title": "THE PUSH TO THE DRIFT MOUTH", "cam": {"fit": [GATE, LINE_C], "pad": 900},
         "do": [{"t": "mark", "at": GATE, "kind": "x", "col": "red", "label": "DRIFT MOUTH (GATE)", "keep": True},
                {"t": "route", "id": "push", "pts": [LINE_C, LASERS, GATE], "col": "cyan", "dashed": True, "label": "THE PUSH", "label_at": 1,
                 "delay": 1.0, "secs": 2.0}]},
    ],
}

template = {
    "id": TYPE,
    "name": "HIVE BEACH: HORDE",
    "board_art": "res://assets/board/hive_beach_horde.png",
    "name_ja": "ハイヴ海岸・大群",
    "difficulty": "B", "difficulty_name": "HARD", "simulation": False, "order": 6, "category": "sortie",
    "_doc": "HIVE BEACH: HORDE (docs/missions/hive_horde_design.md; the Developer 2026-11-18): BEACHHEAD's horde variant, the pitched battle "
            "on the beach, the landing, the Heavy Laser-class up the west trench, the push to the gate (data/sorties/hive_landing_horde). "
            "Beside BEACHHEAD on the board. Written by tools/sortie/gen_hive_horde.py.",
    "sortie": TYPE,
    "zone": "hive_naval", "zones": {"hive_naval": 1},
    "player_wing": "TAKA",
    "idle_banter": False,
    "radio_alias": {"cp_down_four": ["cp_down_four_{flight}", "cp_down_four_taka"], "signal_lost_04": ["signal_lost_04_{flight}", "signal_lost_04_taka"], "grief_01a": ["grief_01b"]},
    "description": "Launch from the carrier into a pitched battle: about a thousand BETA spread over the beach, more rolling down off the "
                   "plain. Thin them out so the landing force can come ashore, rearm at the FOB's frames if you can, then whatever the "
                   "Hive sends at the fleet, and the army's push to the drift mouth.",
}

# --- THE LINES (text only for now: subtitles; recorded later, one-take sessions). Natural, full speech (MISSION_RULES 6.5) ---
RADIO = {
    # THE PITCHED BATTLE
    "st_hh_cp_horde": ("CF", "[urgent]", "タカ小隊、CP。君たちの担当区域、浜から平原の縁までにBETAがおよそ千。トンネルからまだ出てくる。数を減らせ。上陸は君たち次第だ。",
                       "Taka Flight, CP. We estimate about a thousand BETA in your sector, from the strand to the edge of the plain, and more coming up out of the tunnels. Thin them out. The landing waits on you."),
    "st_hh_01_beach": ("01", "[focused] [firm]", "タカ全機、兵器使用自由。浜じゅうに散らばってるわ。真ん中に突っ込まないで。外側から削って、止まらずに動き続けなさい。",
                       "All Taka units, weapons free. They're spread right across this beach, so don't go diving into the middle of them. Pick them off from the edges and keep moving."),
    "st_hh_02_columns": ("02", "[tense] [fast]", "平原からまだ降りてきます！縦隊がいくつも、こっちに向かって！",
                         "There's more coming down off the plain! Columns of them, and they're all heading for us!"),
    "st_hh_03_columns": ("03", "[tense] [determined]", "なら斜面で迎え撃つ。海神のところに固まらせるな。",
                         "Then we meet them on the slope. Don't let them bunch up on the Wadatsumi."),
    "st_hh_cf_a10": ("CF", "[crisp]", "タカ小隊、サンダーボルトが甲板を離れた。浜沿いに低く入ってくる。西側では射線に注意しろ。",
                     "Taka Flight, the Thunderbolts are off their deck. They're coming in low along the strand, so watch your fire on the west side."),
    "st_hh_cp_surge": ("CF", "[urgent]", "平原にまた大群。二波目がそちらに向かっている。崩されるな。",
                       "Another mass coming down the plain. A second surge, heading straight for you. Don't let them break you."),
    "st_hh_cp_secure": ("CF", "[relieved] [firm]", "そこまでだ、タカ小隊。浜の数は十分に減った。上陸部隊が向かっている。海岸、確保。",
                        "That's enough, Taka Flight. The beach is thinned out, and the landing force is on its way in. The beach is secure."),
    "st_hh_cp_secure_t": ("CF", "[urgent]", "タカ小隊、これ以上は待てない。上陸艇を今出す。残りを浜に近づけるな。",
                          "Taka Flight, we can't wait any longer. The landing craft are going in now. Keep whatever's left of them off the strand."),
    "st_hh_01_secure": ("01", "[steady] [warm]", "よくやったわ、みんな。一息つきなさい。ここからはボートを守るのよ。",
                        "Good work, everyone. Take a breath. From here on, we keep them off the boats."),
    # THE BEACH FILLS UP
    "st_hh_cp_deploy": ("CF", "[measured]", "全部隊へ、第一陣の上陸艇が接岸する。戦車、装甲車、その後に砲兵。タカ小隊、揚陸の間は線を守れ。",
                        "All units, the first landing craft are running in. Tanks and IFVs first, then the guns. Taka Flight, hold the line while they come ashore."),
    "st_hh_02_tanks": ("02", "[quiet] [hopeful]", "見て…浜に戦車が上がってる。本当に、やれるかもしれないって思えてきました。",
                       "Look at that... there are tanks on the beach. It actually feels like we might pull this off."),
    "st_hh_03_tanks": ("03", "[dry] [low]", "気を抜くな。ハイヴはまだ本気でこっちを見てもいない。",
                       "Don't get comfortable. The Hive hasn't even properly noticed us yet."),
    "st_hh_cf_frames": ("CF", "[crisp]", "タカ小隊、FOBの補給フレームが浜の水際に立った。四ベイ、いつでも使える。",
                        "Taka Flight, the FOB's reloading frames are up on the strand by the water line. Four bays, ready when you are."),
    # REARM (OPTIONAL)
    "st_hh_cp_reload": ("CF", "[measured]", "タカ小隊、今なら少し時間がある。できるならFOBのフレームで再装備しろ。命令ではないが、私ならそうする。この静けさがいつまで続くかわからない。",
                        "Taka Flight, you've got a window. Rearm at the FOB's frames if you can. It isn't an order, but I'd take it. Nobody knows how long this quiet will last."),
    "st_hh_01_reload": ("01", "[firm]", "聞いたわね。弾か推進剤が半分を切ってる者は、ベイに入りなさい。急いで。",
                        "You heard her. Anyone under half on rounds or propellant, get into a bay. Quickly."),
    # THE HEAVY LASER-CLASS
    "st_hh_cf_ship_hit": ("CF", "[shouting] [urgent]", "CICより、護衛の列に被弾！内陸から、クレーターの縁からの照射だ！何か大きいのがいる！",
                          "CIC reports a hit on the escort line! That beam came from inland, off the crater rim. Something big is up there!"),
    "st_hh_cp_heavy": ("CF", "[urgent] [grim]", "タカ小隊、重光線級だ。二体、ドリフトの入口の西、クレーターの縁にいる。艦隊を撃っている。誰かが止めなければ、沖の艦を全部沈められる。君たちが行け。",
                       "Taka Flight, Heavy Laser-class, two of them, up on the crater rim west of the drift mouth. They're firing on the fleet, and they'll sink every ship out there if nobody stops them. That's you."),
    "st_hh_cp_trench": ("CF", "[firm]", "西の採掘溝から入れ。縁まで機体を隠せる深さがある。溝から出るな、低く飛べ。二体の間で上がれ。",
                        "Go in by the west trench. It's deep enough to hide you all the way up to the rim. Stay in it, stay low, and come up between the two of them."),
    "st_hh_01_trench": ("01", "[focused] [determined]", "タカ、私に続け。浜沿いに西へ、崖の下を抜けて溝に入る。私が言うまで誰も上がらないこと。",
                        "Taka, on me. West along the strand, under the bluff and into that trench. Nobody climbs until I say so."),
    "st_hh_cf_al": ("CF", "[crisp]", "艦隊が平原の光線級にAL弾を撃ち込む。溝の入口までの道を隠す。",
                    "The fleet's putting AL rounds over the plain's Laser-class to cover your way to the trench mouth."),
    "st_hh_02_trench": ("02", "[quiet] [awed]", "壁がこんなに高い…まるで峡谷の中を飛んでるみたい。",
                        "The walls are so high in here... it's like flying down a canyon."),
    "st_hh_03_trench": ("03", "[low] [tense]", "感心してる場合じゃない。上の連中に見つかったら終わりだ。",
                        "Admire it later. If anything up top spots us in here, we're finished."),
    "st_hh_cf_sinking": ("CF", "[shouting] [desperate]", "また一隻やられた！艦首から沈んでいく！タカ小隊、急いでくれ！",
                         "We've lost another one! She's going down by the bow! Taka Flight, hurry!"),
    "st_hh_cp_guards": ("CF", "[urgent]", "気をつけろ、タカ。周りに普通の光線級もいる、それに縁の上に要塞級だ。上がった瞬間に見られるぞ。",
                        "Careful, Taka. There are ordinary Laser-class round them as well, and a Fort-class on the rim. The moment you come up, they'll see you."),
    "st_hh_cf_sinking2": ("CF", "[shouting] [desperate]", "戦艦に直撃！火災、傾いている！タカ小隊、あれを止めてくれ！",
                          "Direct hit on a battleship! She's on fire and listing! Taka Flight, stop those things!"),
    "st_hh_cp_hurry": ("CF", "[shouting] [urgent]", "タカ小隊、艦隊はもう持たない。今すぐ仕留めろ！",
                       "Taka Flight, the fleet can't take much more of this. Kill them now!"),
    "st_hh_cp_heavy_dead": ("CF", "[relieved] [urgent]", "重光線級、二体とも撃破を確認！タカ小隊、艦隊から礼を言う。縁から離れろ。",
                            "Both Heavy Laser-class confirmed down! Taka Flight, the fleet thanks you. Get clear of that rim."),
    "st_hh_cp_heavy_late": ("CF", "[grim]", "最後の一体は艦砲が仕留めた。タカ小隊、縁から離れて陸軍と合流しろ。",
                            "The fleet's guns finished the last one. Taka Flight, get clear of that rim and join up with the army."),
    "st_hh_01_heavy_dead": ("01", "[steady]", "全機、私に続け。陸軍が門に向かって動き出す。そっちへ戻るわよ。",
                            "All units, form on me. The army's moving up for the drift mouth, and we're going with them."),
    # THE PUSH TO THE GATE
    "st_hh_cp_push": ("CF", "[firm]", "全部隊へ、陸軍がドリフトの入口へ前進する。タカ小隊、エプロンに残る光線級を片付けろ。艦砲が仕事をできるように。",
                      "All units, the army is moving up for the drift mouth. Taka Flight, clear out what's left of the Laser-class on the apron so the fleet's guns can work."),
    "st_hh_01_push": ("01", "[focused]", "タカ、ここからは陸軍の目と牙よ。戦車から離れないで、流れてくる連中を寄せつけないこと。",
                      "Taka, we're the army's eyes and teeth now. Stay with the tanks and keep the streams off them."),
    "st_hh_cf_forts": ("CF", "[crisp]", "光線級が減った。戦艦は要塞級に目標を移す。外れも多いが、助けにはなる。",
                       "With the Laser-class thinned out, the battleships are shifting fire onto the Fort-class. Expect a lot of misses, but it'll help."),
    "st_hh_cp_forts": ("CF", "[urgent]", "ハイヴから要塞級が出てきた。陸軍の線に向かっている。タカ小隊、仕留めろ。",
                       "Fort-class coming out of the Hive, heading for the army's line. Taka Flight, put them down."),
    "st_hh_03_laser": ("03", "[shouting] [urgent]", "光線級！まだ出てくるぞ、門のそばだ！低く！",
                       "Laser-class! More of them coming up by the gate! Stay low!"),
    "st_hh_02_laser": ("02", "[shouting] [scared]", "また光線級です！トンネルから、すぐそこ！",
                       "More Laser-class! Out of the tunnel, right there!"),
    "st_hh_cp_gate_hold": ("CF", "[firm]", "陸軍がドリフトの入口に着いた。タカ小隊、陸軍が陣地を固めるまで一緒に守れ。流れてくる連中を寄せつけるな。",
                           "The army's at the drift mouth. Taka Flight, hold it with them until they've dug in. Keep those streams off them."),
    "st_hh_cp_gate_hold_t": ("CF", "[firm]", "要塞級はまだいるが、陸軍は入口に着いた。タカ小隊、陸軍と一緒に守れ。残りは艦砲に任せろ。",
                             "There are still Fort-class out there, but the army's reached the drift mouth. Taka Flight, hold it with them. Leave the rest to the fleet's guns."),
    "st_hh_01_gate": ("01", "[determined]", "跳躍で入口の周りを回るわよ。陸軍の上に何も通さないこと。",
                      "Jump mode, round the gate. Nothing gets onto the army."),
    "st_hh_cp_gate_wave": ("CF", "[urgent]", "ハイヴの中から大きな集団。門に向かっている。来るぞ。",
                           "A big mass coming up from inside the Hive, heading for the gate. Here they come."),
    "st_hh_cp_done": ("CF", "[relieved]", "そこまでだ、タカ小隊。陸軍はドリフトの入口に陣取った。よくやった。空母に戻れ。",
                      "That's it, Taka Flight. The army's dug in at the drift mouth. Good work. Head back to the carrier."),
    "st_hh_01_done": ("01", "[tired] [warm]", "全機、私に続け。帰るわよ。",
                      "All units, form on me. We're going home."),
}
BRIEF = {
    "hh_b_horde": ("[grim] [firm]", "浜にBETAがおよそ千。一つの塊ではない。浜から平原の縁まで散らばっている。正面からの会戦だ。数を減らせ。全部を倒す必要はない。上陸部隊が上がれるだけでいい。",
                   "There are about a thousand BETA on that beach. Not in one mass: spread from the strand to the edge of the plain. This is a pitched battle. Thin them out. You don't have to kill every one, only enough for the landing force to get ashore."),
    "hh_b_frames": ("[measured]", "浜を取れば、陸軍が上がってくる。戦車、砲、そしてFOBの補給フレーム。補給は命令ではない。だが時間があるなら使え。",
                    "Once the beach is ours, the army comes ashore: the tanks, the guns, and the FOB with its reloading frames. Rearming there isn't an order. But if you get the time, use it."),
    "hh_b_heavy": ("[grim]", "艦隊は沖にいる。ハイヴが艦隊を狙ってきたら、それを止めるのもお前たちの仕事だ。西の採掘溝はクレーターの縁まで続いている。覚えておけ。",
                   "The fleet will be sitting offshore. If the Hive goes for the ships, stopping it is your job too. The west trench runs all the way up to the crater rim. Remember that."),
    "hh_b_push": ("[firm]", "最後に、陸軍のドリフトの入口への前進を支援しろ。トンネルから流れてくる連中を抑え、近くの要塞級を潰せ。陸軍が陣地を固めれば、お前たちは帰れる。",
                  "Last, support the army's push to the drift mouth. Keep the streams coming out of the tunnels off them, and kill any Fort-class nearby. Once the army has dug in, you can come home."),
}

# --- THE DEBUG SCENES (short checks, one a stage: data/debug_scenes.json, by id) ---
ROLL = "start:carrier,beach:pitched,deploy:frames,reload:fob,heavy:trench,push:gate,rtb:fleet"


def scene(sid, name, about, beat, t=0.0, extra=None, pre=None, player="hover", alt=40.0, big=False):
    st = {"mission": TYPE, "roll": ROLL, "seed": 4242, "tier": "B", "beat": beat, "t": t, "player": player, "alt": alt, "invuln": True, "tough": True}
    if big:
        st["roll"] += ",beta:big"
    if pre:
        st["pre"] = pre
    if extra:
        st.update(extra)
    return {"id": sid, "category": "MISSIONS", "name": name, "about": about, "story": st}


SCENES = [
    {"id": "play_hive_horde", "category": "PLAYTESTING", "name": "HIVE BEACH: HORDE (THE HIVE COAST)",
     "about": "The real sortie from the start, a fresh roll each time, your flight as normal (not invulnerable). Off the record: no deaths, credits or awards kept.",
     "story": {"mission": TYPE}},
    {"id": "play_hive_horde_big", "category": "PLAYTESTING", "name": "HIVE BEACH: HORDE, THE BIGGER HORDE (TRIAL)",
     "about": "The same sortie from the start with 2.2 times the BETA: about 3,600 awake on the beach at once (1,650 now). A trial: the real "
              "mission is unchanged. Off the record.",
     "story": {"mission": TYPE, "roll": ROLL + ",beta:big", "seed": "fresh", "tier": "B"}},
    scene("hh_beach_battle_big", "HIVE BEACH: HORDE - THE PITCHED BATTLE, THE BIGGER HORDE (TRIAL)",
          "THE PITCHED BATTLE (TEST) with 2.2 times the BETA, about 3,600 awake. Invulnerable.",
          "hh_beach", t=45.0, big=True, pre=[[100.0, "fleet_fire", True], [100.0, "front_life", True], [90.0, "ally_spawn", "a6"], [90.0, "ally_spawn", "a10"]]),
    scene("hh_beach_battle", "HIVE BEACH: HORDE - THE PITCHED BATTLE (TEST)",
          "HIVE BEACH: HORDE 45 s into THE PITCHED BATTLE: ~1,000 BETA spread over the beach, the columns about to roll down off the plain, the "
          "stream topping it up. You hovering 40 m over the strand. Invulnerable. Watch the awake count (DIRECTOR lines) and the frame rate.",
          "hh_beach", t=45.0, pre=[[100.0, "fleet_fire", True], [100.0, "front_life", True], [90.0, "ally_spawn", "a6"], [90.0, "ally_spawn", "a10"]]),
    scene("hh_deploy", "HIVE BEACH: HORDE - THE BEACH FILLS UP (TEST)",
          "HIVE BEACH: HORDE at COVER THE LANDING, 60 s in: the landing craft grounding, tanks and IFVs driving up off the strand, the FOB's "
          "rig trucks coming. You hovering over the bluff. Invulnerable.",
          "hh_deploy", t=60.0, pre=[[300.0, "fleet_fire", True], [300.0, "front_life", True], [300.0, "ally_spawn", "a6"], [300.0, "ally_spawn", "a6_far"],
                                  [300.0, "ally_spawn", "a10"]],
          extra={"start": "start_heading", "start_heading": "start"}, alt=60.0),
    scene("hh_reload", "HIVE BEACH: HORDE - REARM AT THE FOB (TEST)",
          "HIVE BEACH: HORDE at REARM (OPTIONAL): the frames up on the strand, the flight sent to them. Invulnerable.",
          "hh_reload", pre=[[300.0, "craft_run", "fob"], [250.0, "convoy_call"], [300.0, "fleet_fire", True]]),
    scene("hh_trench_run", "HIVE BEACH: HORDE - UP THE WEST TRENCH (TEST)",
          "HIVE BEACH: HORDE on the run to the Heavy Laser-class: the flight at the west trench's mouth in NOE, the pair up on the rim firing on "
          "the fleet. Invulnerable.",
          "hh_trench", t=60.0, player="noe", extra={"start": "trench_mouth", "start_heading": "trench_mid", "speed": 70.0},
          pre=[[60.0, "heavy_raise", HL_RAISE], [60.0, "wake", "hh_trench"], [300.0, "fleet_fire", True]]),
    scene("hh_heavy_site", "HIVE BEACH: HORDE - THE HEAVY LASER-CLASS ON THE RIM (TEST)",
          "HIVE BEACH: HORDE as the flight comes up out of the west trench between the two Heavy Laser-class (A1, A2): their guard of ordinary "
          "Laser-class out, the Fort-class by A1, the pair charging at the fleet. You hovering 30 m up at the trench's top. Invulnerable.",
          "hh_heavy_kill", pre=[[40.0, "heavy_raise", HL_RAISE], [40.0, "wake", "hh_trench"], [300.0, "fleet_fire", True]], alt=30.0),
    scene("hh_push_gate", "HIVE BEACH: HORDE - THE PUSH TO THE DRIFT MOUTH (TEST)",
          "HIVE BEACH: HORDE as the ceiling goes up (hh_push_lift): the flight straight for the drift mouth, the tanks, IFVs, A-10s and A-6s "
          "moving up, the thin guard cleared, then the short light hold. You hovering by the apron. Invulnerable.",
          "hh_push_lift", pre=[[300.0, "fleet_fire", True], [300.0, "front_life", True], [300.0, "ally_spawn", "a6"], [300.0, "ally_spawn", "a10"],
                               [300.0, "ally_spawn", "hh_wave1"], [300.0, "ally_spawn", "hh_wave2"], [300.0, "ally_spawn", "hh_wave3"]], alt=50.0),
    scene("orbital_divers", "HIVE BEACH: HORDE - THE ORBITAL DIVERS (TEST)",
          "HIVE BEACH: HORDE 45 s into THE PITCHED BATTLE: 4 s in, Taka 5-8 and two of your own flight are lost, and CP sends the UN's orbital "
          "divers: the pods come down out of the sky half a minute later, blow apart, and the pieces and the four TSFs land. Invulnerable.",
          "hh_beach", t=45.0, pre=[[100.0, "fleet_fire", True], [100.0, "front_life", True], [90.0, "ally_spawn", "a6"]],
          extra={"divers_test": {"at": 4.0, "own": [2, 3]}}),
    # (the full sortie has these from the carrier's start (a6, a6_far, a10) and the deploy's craft_runs; the debug scenes
    # start mid-way, so they spawn them up front: the Performance Agent 2026-11-20 found the push's army missing here)
]


def write(path, d):
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8", newline="\n") as f:
        json.dump(d, f, ensure_ascii=False, indent=1)
        f.write("\n")
    os.replace(tmp, path)


def write_text(path, text):
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    os.replace(tmp, path)


os.makedirs(OUT, exist_ok=True)
for fn in os.listdir(OUT):
    if fn.endswith(".json"):
        os.remove(os.path.join(OUT, fn))  # (our own folder only: every pack is written below)
write(os.path.join(OUT, "sortie.json"), sortie)
write(os.path.join(OUT, "beach_pitched.json"), beach_pitched)
write(os.path.join(OUT, "deploy_frames.json"), deploy_frames)
write(os.path.join(OUT, "reload_fob.json"), reload_fob)
write(os.path.join(OUT, "heavy_trench.json"), heavy_trench)
write(os.path.join(OUT, "push_gate.json"), push_gate)
# (looked up per type with no base fallback: BEACHHEAD's, copied)
for fn in ("relief.json", "other_wing.json"):
    d = json.load(open(os.path.join(BASE_DIR, fn), encoding="utf-8"))
    d["_doc"] = "HIVE BEACH: HORDE's copy of BEACHHEAD's %s (tools/sortie/gen_hive_horde.py). " % fn + str(d.get("_doc", ""))
    write(os.path.join(OUT, fn), d)
write(os.path.join(ROOT, "data", "missions", TYPE + ".json"), template)
# (fields a recording added to a line since, "v4_say" and so on, are kept)
rp = os.path.join(ROOT, "data", "radio_lines_horde.json")
was = json.load(open(rp, encoding="utf-8"))["lines"] if os.path.exists(rp) else {}
radio = {}
for k, v in RADIO.items():
    e = {"speaker": v[0], "tags": v[1], "ja": v[2]}
    e.update({x: y for x, y in was.get(k, {}).items() if x not in ("speaker", "tags", "ja", "en")})
    e["en"] = v[3]
    radio[k] = e
write(rp, {
    "_doc": "HIVE BEACH: HORDE's radio (tools/sortie/gen_hive_horde.py writes this: edit there). Text only until recorded.",
    "lines": radio})
# the briefing lines, by id (the file's own format: indent 2)
bp = os.path.join(ROOT, "data", "briefing_lines.json")
bl = json.load(open(bp, encoding="utf-8"))
bl0 = copy.deepcopy(bl)
have = {l["id"]: i for i, l in enumerate(bl["lines"])}
for k, v in BRIEF.items():
    e = {"id": k, "speaker": "HQ", "tags": v[0], "ja": v[1], "en": v[2]}
    if k in have:
        bl["lines"][have[k]] = e
    else:
        bl["lines"].append(e)
if bl != bl0:  # (nothing of ours changed: the file's own layout left alone)
    write_text(bp, json.dumps(bl, ensure_ascii=False, indent=2) + "\n")
# the debug scenes, by id: one preset a line, after LASERJAGD - HORDE's playtest presets (the file's own format)
dp = os.path.join(ROOT, "data", "debug_scenes.json")
lines = open(dp, encoding="utf-8").read().split("\n")
ids = {s["id"] for s in SCENES} | {"hh_push_forts"}  # (and the retired ones)
keep = [l for l in lines if not any(l.startswith('  {"id": "%s"' % i) for i in ids)]
at = next(i for i, l in enumerate(keep) if l.startswith('  {"id": "play_line"')) + 1
new = ["  " + json.dumps(s, ensure_ascii=False) + "," for s in SCENES]
out = keep[:at] + new + keep[at:]
json.loads("\n".join(out))  # (still valid)
write_text(dp, "\n".join(out))
n = sum(int(f["count"]) for f in mission["formations"])
sec = sum(int(f["count"]) for f in mission["formations"] if f["group"] in ("hh_bluff", "hh_strand", "hh_plain", "hh_cols", "beach_l"))
print("wrote", OUT, "| formations: %d BETA in all (B), the beach sector %d awake at the start, %d Laser-class" %
      (n, sec, sum(int(f.get("lasers", 0)) for f in mission["formations"])))
