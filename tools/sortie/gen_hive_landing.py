#!/usr/bin/env python3
"""OPERATION: BEACHHEAD (the naval Hive landing, phase 1): writes the sortie type data/sorties/hive_landing/*.json, its
template data/missions/hive_landing.json, its radio lines (data/radio_lines_landing.json) and its briefing lines (into
data/briefing_lines.json). Design: docs/missions/hive_landing_design.md (read docs/MISSION_RULES.md first).

  python tools/sortie/gen_hive_landing.py

The Developer 2026-11-03: "launch from the carrier (player goes up in the elevator, then launches off the ship), flight to
the shore, initial fighting actions (low laser ceiling), fighting to secure a beach head as allied forces like tanks etc and
equipment is unloaded ... secure a beach head, restock / refuel, and push to a tunnel entrance, allowing a 2nd phase of
mission which would be the hive assault proper (not done yet) ... fun, exciting, challenging not frustrating, lots of
atmosphere"; GPT's critique folded in (docs/missions/hive_landing_design.md).

The map: THE HIVE (COAST) (data/zones/hive_naval.json): the Hive at [0, 0], the strand ~z 8000, the fleet in the deep water.
Shared systems only: ONE route authority (the lead's "plan"), ONE wave director, line posts on the beachhead's line (the
defences' line), Allies (the landing force: "ally_spawn" brings each wave of it ashore), Resupply's supply drop (the
fleet's guns fire the canisters), LaserNet (the Laser-class on the apron: the low ceiling over the water and the beach).

STAGES (each a hidden roll where it has variants; the grade itself rolled and hidden, like LASERJAGD):
  start   carrier     the deck launch (story "carrier_start", scripts/zone_fleet.gd; "air_start" the fallback), the run in
  beach   armour | guns | damaged   THE LANDING'S CONDITION: clear the bluff, hold the line while the landing force
                      comes ashore in three waves (more tanks / more guns / a landing craft hit, a thinner first wave)
  supply  drop        THE RESTOCK: the fleet fires supply canisters onto the beachhead; open one
  push    front | flank | counter   THE DRIFT MOUTH'S DEFENCE: kill the Laser-class on the apron (the ceiling lifts),
                      then take gate g02 and hold it while the engineers mark the way in (a Grappler-heavy guard on the
                      gate / a Tank-class infiltration round the flank at the army / a counterattack while the engineers work)
  rtb     fleet       back out over the water to the carrier
Plus the sub-roll "lz" (the grade's chance): a second Laser-class group, west on the apron.
"""
import json
import os
import random

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "data", "sorties", "hive_landing")
REF = json.load(open(os.path.join(ROOT, "data", "sorties", "refugee", "sortie.json"), encoding="utf-8"))
GRADES = ["C", "B", "A", "S"]

# --- the map's places (data/zones/hive_naval.json + its baked points: x east, z south, metres) ---
HIVE = [0, 0]
CARRIER = [0, 12600]  # the fleet's station, ~4.5 km off the strand
START = [0, 11700]  # just off the carrier's bow (the air start's place; the deck launch flies off here too)
BEACH = [0, 8100]  # the strand, mid-frontage
BLUFF = [0, 6500]  # the bluff top over the strand: what the landing must have
LINE_C = [0, 5650]  # the beachhead's line, on the bluff's top, facing the Hive
LINE = [[-2700, 5760], [-1350, 5680], [0, 5650], [1350, 5680], [2700, 5760]]
SECTORS = {"W": [-1700, 5700], "C": [0, 5650], "E": [1700, 5700]}  # three readable sectors (GPT: "only three")
DROP = [0, 6150]  # where the fleet puts the canisters: behind the line, on the bluff top
GATE = [1735, 2068]  # gate g02: THE DRIFT MOUTH (the way in for phase 2; tunnels: hive_naval "tunnels" g02)
LASERS = [1600, 3700]
GATE_POST = [1831, 2183]  # (the flight's post at the drift mouth: out on the bench, 150 m in front of the sealed arch, a39cfded5)  # the Laser-class on the apron: their sight lines reach the water (the low ceiling)
LZ2 = [-2300, 3300]  # the rolled second group, west
FLANK = [-3600, 4300]  # the flank variant's Tank-class, out west of the push lane
PARK = [0, -7500]  # the director's pool: beyond the Hive
STRAND_W, STRAND_C, STRAND_E = [-1500, 7980], [300, 8030], [1800, 7960]  # where each wave rolls off the landing craft
MUSIC_HOLD = ["res://audio/music/decisive_final_hit.mp3", 0.0, 0.0, 177.0, -2.4, 6.0]  # (holding the beach, the Developer 2026-11-08, in place of NDIV-Battle3; -2.4 dB matches its level)
MUSIC_PUSH = ["res://audio/music/break_the_heavens.mp3", 0.0, 0.0, 237.4, -2.0, 3.0]  # (the Laser-class push, the Developer 2026-11-04: "replace the laser class push with break the heavens")
MUSIC_GATE = ["res://audio/music/were_going_under.mp3", 0.0, 0.0, 222.1, -1.0, 2.0]  # (holding the drift mouth, the Developer 2026-11-04: "for holding the gate, use we're going under")
MUSIC_CLIMAX = ["res://audio/music/running_out_of_time_2.mp3", 2.78, 23.427, 115.735, -1.0, 2.0]
# THE OTHER FLIGHTS (scripts/front_flights.gd, the Developer 2026-11-03: "make it feel like a war with other flights fighting in
# the distance"): wings of Type-89s on the other sectors 4-8 km off, firing down, now and then one lased out of the sky; the
# other beaches along the coast under the fleet's guns. Cosmetic, every machine its own from the seed.
FRONT_EXTRA = {"flights": {
    "n": 5, "size": [3, 4],
    "areas": [{"c": [-6000, 6900], "r": 2200, "dir": [1, 0.05]}, {"c": [6500, 6900], "r": 2200, "dir": [1, -0.05]},
              {"c": [-5000, 3200], "r": 2000, "dir": [0.6, -0.8]}, {"c": [5500, 3000], "r": 2000, "dir": [0.6, 0.8]}],
    "lasers": [[-2600, -2600], [2800, -2400], [-3800, 900], [3700, 1100], [0, -4200], [-1200, 3200]],
    "loss_every": [30, 60],
    "beaches": [[-10500, 7300], [11000, 7300]]}}


# THE FLEET (scripts/zone_fleet.gd; the Developer 2026-11-03: "is there a good naval presence i.e. multiple tsf carriers for
# all the TSFs, battleships firing periodically etc. Heavy laser class firing back at the ships etc"): our carrier, two more
# carriers launching the other sectors' wings, four battleships (the near two shell our way in, then lift their fire inland
# with the push: the cue fleet_aim; the far two the other beaches), six destroyers. Under fire the whole mission
# (scripts/fleet_damage.gd): the Laser-class burn at the ships, a ship now and then gutted; the rolled Heavy Laser-class
# (data/sorties/strains.json "hive_landing") goes for them. Our carrier only scarred: the flight lands on her.
BLUFF_PTS = [[0, 6700], [-900, 6500], [900, 6600], [0, 6300]]
PLAIN_PTS = [[0, 4500], [-1300, 4700], [1300, 4700], [-600, 3950], [600, 3950]]  # ahead of the beachhead's line (~1 km out)
APRON_PTS = [[1600, 3450], [1250, 3900], [1950, 3850], [-2300, 3150]]  # the Laser-class's apron: shells to draw their fire
# (where the army stops, up behind the gate; the engineers right at it; the TSAs' 2.2 km pods reach past it from further back)
ENG_POST = [1735, 2300]
ENG_STAGE = [1735, 3100]


def nerves(*which):
    """A beat's "lulls" (scripts/story_lulls.gd): the flight's nerves in its quiet stretches, only with no BETA close."""
    ex = {"a": ["a_02", "a_03"], "b": ["b_02", "b_01"], "c": ["c_02", "c_03"], "d": ["d_03", "d_01"], "e": ["e_02", "e_03"],
          "f": ["f_02", "f_03"], "g": ["g_03", "g_02", "g_03b"], "h": ["h_02", "h_01"]}
    return {"after": 6.0, "soon": 6.0, "calm": 350.0, "roll": 900.0, "say": [{"ids": ["st_hl_bt_" + i for i in ex[w]]} for w in which]}


ENG_R = 90.0
FORT_GATE = [2300, 1300]  # (the gate's Fort-class: out of the Hive's east side, 1.1 km of easy ground to the engineers, ~220 s at its walk)
FORT_MEET = [2200, 1480]  # (where the flight goes to meet it: on its line, ~40 s out from where it starts)
A6_POST_W, A6_POST_E = [1250, 3050], [2220, 3050]
A6_FAR_W_POST, A6_FAR_E_POST = [-2000, 6050], [2400, 6050]  # (the line's flanks; the walk checked: slope 0.25 at worst)
# THE A-10s (the Developer 2026-11-07: "id like them to be brought close to th shore via TSF carrier, they can fly over the water in,
# land, and start gunning stuff down to help the amphibious dudes, and then they should be avialable to eventually push to the gate
# to hold that, theyve been performance optimised but we stil need to watch out"): four on the deck of a carrier brought in ~2.2 km
# off the west strand (ZoneFleet "carriers" [x, z, heading, true]: her deck the Allies' ground), lifting off as the flight takes the
# beach, hovering in over the water (Allies.mech_sea) and planting on the strand by the A-6s; up to the gate with the army's push.
A10_CARRIER = [-3300, 10150]
A10_LAND = [-650, 7700]
A10_LINE = [0, 5450]  # (the Developer's playtest 2026-11-22: "they literally land right before a hill so they cant see anything": [-300, 6100] sat 44 m up at the foot of the 60 m rise to the plateau the line holds; now up on it, 200 m in front of the line, where they see the plain)
# (the Developer 2026-11-09, "check A10 and the A-6s are always doing something useful": behind the line for the hold and the restock; they stood on the strand, 2 km short of the fight)
A10_GATE = [1735, 2850]  # (behind the tanks' line at 2650, in front of the engineers' stage: the rotaries reach the drift mouth)
# (ammo_k: six magazines' worth (one ran dry ~90 s after landing; each burns ~30 rounds/s), refilled off the FOB's trucks ("ally_rearm")
# as the Heavy Laser-class goes down and again as they're sent up to the gate)
A10_GROUP = [{"name": "a10", "type": "a10", "count": 4, "at": A10_CARRIER, "face": 0, "formation": "line", "spacing": 80, "go_spacing": 220.0, "orders": "hold", "ammo_k": 6.0}]  # (go_spacing: spread wide wherever they're sent, the Developer 2026-11-22 "spread them out a tad more"; 80 on the pad)
# THE FLEET ON THE FORT-CLASS (the Developer 2026-11-07: "have the ships target the fort class, they still miss, shells get shot down
# by laser class, but they help"): a share of the salvos on the live Fort-class near the beachhead and the push, wherever they are
FORT_SHELL_C, FORT_SHELL_R = [600, 4800], 5200.0
GATE_PTS = [[1700, 1350], [1150, 1600], [2300, 1600], [1735, 950]]  # the drift mouth's approaches, past the gate
FLEET = {"carrier": [CARRIER[0], CARRIER[1], 0],  # (bow to the beach, the flight off over it: the Developer 2026-11-08, "having the TSFs lead vertically (i.e. across length of the ship) looks better"; was broadside, 90)
         "battleships": [[-2400, 10900, 90, 11], [2500, 11100, 90, 12], [-10200, 10600, 90, 13], [10600, 10700, 90, 14]],
         "carriers": [[-6800, 13600, 0], [7400, 13900, 0], [A10_CARRIER[0], A10_CARRIER[1], 90, True]],  # (the last: the A-10s' pad)
         "escorts": [[-1300, 11500, 30, 11], [1500, 13900, 180, 12], [-4300, 12300, 90, 13], [4600, 12500, 90, 14],
                     [-8800, 12000, 80, 11], [9300, 12100, 100, 12]],
         "bombard": {"ships": [0, 1], "at": BLUFF_PTS},
         "far_bombard": {"ships": [2, 3], "at": [[-10500, 7000], [-11000, 6600], [-9900, 6800], [11000, 7000], [10600, 6600], [11400, 6800]]},
         "damage": {"far_lasers": [[-9000, 3500], [9500, 3600], [-6000, 1500], [6500, 1800], [-12000, 4500], [12500, 4400]], "seed": 77}}
HEAVY_SHIP = {"cool": 50.0, "hits": 2, "first": True}  # ("first": ships before TSFs, HeavyLaser.ships_first: the Developer 2026-11-09)
HEAVY_GATE = [2500, 2600]  # (was 3300, 3200, where the terrain hid all 13 ships from it, so TSFs were all it could shoot: here it sees 12 of them, the Developer 2026-11-09) (round 6: the strain's, data/sorties/strains.json hive_landing "heavy" "at": by the drift mouth, its Fort-class either side; the flight's after the apron)
HEAVY_EAST = [5200, 6300]  # (round 6: a third, east of the beachhead: the fleet's and the other flight's problem)
HEAVY_AT = [-3900, 6300]  # (round 6: now a fixed one, the mission's "heavy_lasers") (data/sorties/strains.json hive_landing "heavy" "at": the high ground west of the beachhead)
# THE HEAVY LASER-CLASS, RAISED (the Developer 2026-11-05: "leave them out at the start ... then a ship gets hit and its the
# heavy laser, a small group has appeared with a fort / forts escort, maybe like 3 groups of 1 of each spread out, so we have
# to go deal with at least one"): none on the map till the beachhead's held, then three come up far off (story_sortie.gd
# "heavy_raise"), each with a Fort-class 300 m in front of it toward the beachhead; one dead and the flight goes on; the
# others the other flights' and the fleet's ("heavy_kill_rest" a while after)
HL_RAISE = [{"x": HEAVY_AT[0], "z": HEAVY_AT[1], "first": 1.0, "fort": [-3620, 6200]},
            {"x": HEAVY_GATE[0], "z": HEAVY_GATE[1], "first": 9.0, "fort": [2330, 2850]},
            {"x": HEAVY_EAST[0], "z": HEAVY_EAST[1], "first": 17.0, "fort": [4920, 6150]}]


# THE BETA SPREAD OUT (the Developer 2026-11-05: "beta in general can have very spread out packs reflecting they are
# everywhere but not all clumped together"): a group as n small packs scattered over a box, the count shared out (seeded:
# the same every run of the generator)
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


BEACH_MIX = {"tank": 0.76, "warrior": 0.05, "grappler": 0.19}
# (round 2, the Developer 2026-11-05: "beta are back to being super clumped up"; "want them super spread out and just
# generally everywhere so theres a constant low level threat punctuated by denser packs": the 18 tight packs read as
# clumps. Now a THIN LAYER over the whole front (very wide ellipses, ~1 BETA per 60 m) and a few denser packs in it)
def thin(group, cells, count_each, mix, **extra):
    return [dict({"group": group, "at": list(c[:2]), "rx": float(c[2]), "rz": float(c[3]), "count": count_each, "drift": 0.0,
                  "mix": dict(mix)}, **extra) for c in cells]


BEACH_PACKS = (thin("bluff", [(-1800, 6550, 1000, 480), (1800, 6550, 1000, 480), (0, 6400, 900, 400)], 120, BEACH_MIX)
               + scatter("bluff", 4, -2600, 2600, 6150, 7000, 200, BEACH_MIX, 11, r=(110.0, 85.0))
               + thin("strand", [(-1500, 7650, 1100, 320), (1900, 7650, 1100, 320)], 130, BEACH_MIX)
               + scatter("strand", 3, -2400, 2800, 7400, 7950, 160, BEACH_MIX, 12, r=(110.0, 85.0))
               # (THE LANDING, the Developer 2026-11-15: "increase the numbers but in particular around the area where we land
               # on the beach, not dense packs but just spread out in that general area": 18 loose awake groups, ~360)
               + scatter("landing", 18, -3000, 3000, 6000, 7900, 360, BEACH_MIX, 31, r=(200.0, 135.0)))
# (the beach's own Laser-class, small packs dotted over the bluff top and behind it: in the fight, no objective of their
# own; lurking till the flight's in on the strand (else they'd see the carrier's deck 9 km out))
BEACH_LASERS = [dict(f, lasers=2 + i % 2, laser_spread=40.0, asleep=True, lurk=True)
                for i, f in enumerate(scatter("beach_l", 7, -3100, 3100, 5200, 7000, 100,
                                              {"tank": 0.85, "warrior": 0.05, "grappler": 0.1}, 13, r=(60.0, 45.0)))]
# (inland, between the beachhead and the raised Heavy Laser-class: thin packs to fly through, not empty ground; asleep
# till the Heavy Laser-class come up; and a pack behind each of them)
INLAND = (thin("inland", [(-4200, 5000, 1300, 1000), (-1600, 4100, 1300, 900), (1600, 4300, 1300, 900), (4400, 4900, 1300, 1000)],
               60, {"tank": 0.8, "warrior": 0.05, "grappler": 0.15}, asleep=True)
          + scatter("inland", 7, -5200, 6200, 2800, 6300, 240, {"tank": 0.8, "warrior": 0.05, "grappler": 0.15}, 14, r=(110.0, 85.0),
                  avoid=[(LINE_C[0], LINE_C[1], 900.0), (BLUFF[0], BLUFF[1], 900.0)] + [(h["x"], h["z"], 450.0) for h in HL_RAISE],
                  asleep=True)
          + [{"group": "inland", "at": [h["x"] - (h["fort"][0] - h["x"]), h["z"] - (h["fort"][1] - h["z"])], "rx": 90.0, "rz": 70.0,
              "count": 45, "drift": 0.0, "asleep": True, "mix": {"tank": 0.75, "warrior": 0.05, "grappler": 0.2}} for h in HL_RAISE])


# THE BETA'S TUNNELS (the Developer 2026-11-04: "you can have tunnels where beta emerge (TSFs cant go in too small)"; the holes
# on hive_naval, tools/gen_hive.gd): the director's waves come up out of the nearest one clear of every pilot
# (WaveDirector "from": "tunnels"); the plain's for the beach and the hold, the drift mouth's flanks and the apron's for the gate
# (hive_naval_points.json "burrow" role, commit a39cfded5: each one's "spawn", 22 m out of its mouth; the mouth's a hard box)
TUNNELS_PLAIN = [[-1300, 4672], [-200, 4322], [1100, 4672], [1050, 3322], [2200, 3522]]
TUNNELS_GATE = [[1364, 2367], [2164, 2367], [1050, 3322], [2200, 3522]]
# THE FORTS FAR OFF (the Developer 2026-11-04: "forts in the background at a great distance just for ambience (player doesnt
# have to go fight them)"): Fort-class standing round the Hive 4-8 km from the beachhead, asleep unless a pilot flies right
# up to one (wake_r)
FORTS_FAR = [{"x": -4300, "z": 1300, "wake_r": 700.0}, {"x": 4700, "z": 900, "wake_r": 700.0},
             {"x": -2700, "z": -1900, "wake_r": 700.0}, {"x": 2900, "z": -2300, "wake_r": 700.0},
             {"x": -6600, "z": 3900, "wake_r": 700.0}, {"x": 7100, "z": 3600, "wake_r": 700.0}]
# THE FORTS ON THE FRONT (round 6, the Developer 2026-11-04: "have like ~20 across the entire beach front to make it a real
# war"; "spread a little further in too"): sixteen Fort-class on the BETA's side of the beachhead, 0.3-4 km inland of the line, clear of the tunnels,
# asleep till a pilot comes within wake_r (with the six far off and the strain's guards: ~20)
FORTS_FRONT = [{"x": x, "z": z, "wake_r": 1600.0} for x, z in
               [(-2800, 6200), (-3700, 6900), (-3700, 4400), (-2500, 5000), (-2000, 3900), (500, 4900), (2600, 4600),
                (3600, 5300), (4800, 4600), (2700, 6100), (1100, 5700), (-1200, 5600), (-800, 3500), (4600, 3400), (-3000, 2600), (3600, 6800)]]
# (2026-11-15, the Developer: "move some of the more distant fort class nearer the beach head": the six farthest of these,
# 6-8 km off, brought to within ~2 km of the landing)
SUPPLY_AMMO = 0.75  # (the restock's check: canisters if the flight's rounds (or yours) are under this share ...
SUPPLY_PROP = 45.0  # ... or the lowest tank under this %)
GATE_DROP = [1650, 2900]
FOB = [300, 7840]  # THE FOB: the reloading frames on the strand by the water line
LIFT_DROP = [1500, 3500]  # (the restock before the gate: on the apron, the Laser-class there dead)  # (the second restock: behind the drift mouth's fight, toward the army)  # (the Heavy Laser-class on the fleet: 50 s between shots, two to sink a ship)


def plan(to, speed=130.0, agl=14.0, end="post", via=None):
    d = {"mode": "plan", "to": to, "speed": speed, "agl": agl, "end": end}
    if via:
        d["via"] = via
    return d


# --- THE WAVES: from the Hive down the plain. The small classes first, Grappler-class from the second tier, a handful of
# Destroyer-class (the cap) only later; tank-heavy (the Developer's preference on REFUGEE) ---
def tiers(k, d):
    base = [  # (round 2: more formations a tier, the beach, the hold and the gate share the pool and a spent one only goes
        # back in it once nobody's near: BEACHHEAD's hold sent 1 wave of 5 with 2 a tier)
        (4, 140, {"tank": 0.818, "warrior": 0.05, "grappler": 0.132}),
        (4, 220, {"tank": 0.798, "warrior": 0.05, "grappler": 0.152}),
        (3, 320, {"tank": 0.794, "warrior": 0.05, "grappler": 0.156}),
        (3, 420, {"tank": 0.79, "warrior": 0.05, "grappler": 0.16}),
    ]
    return [{"pool": n, "count": int(round(c * k)), "destroyers": d[i], "mix": mx, "rx": 420.0 + 60.0 * i, "rz": 240.0 + 30.0 * i}  # (round 6: spread out, x2.5)
            for i, (n, c, mx) in enumerate(base)]


TIER_K = {"C": (1.05, [2, 2, 3, 4]), "B": (1.3, [2, 3, 4, 5]), "A": (1.55, [3, 4, 5, 5]), "S": (1.75, [3, 4, 5, 5])}  # (round 6: 2-5 Destroyer-class a wave)  # (x1.3: round 2)
HOLD_T = {"C": 120.0, "B": 120.0, "A": 135.0, "S": 150.0}  # MISSION_RULES 4.1
GATE_T = {"C": 110.0, "B": 120.0, "A": 130.0, "S": 140.0}  # the engineers' time at the drift mouth
LZ = {"C": 0.15, "B": 0.35, "A": 0.6, "S": 0.85}  # the second Laser-class group's chance
# THE DESTROYER CHARGE (A / S only, once a sortie: MISSION_RULES 3.1): a line of Destroyer-class out of the dust at the
# beachhead's line while the landing waves are coming in (GPT: "breaks through toward an unloading craft")
SETPIECE = {"pace": "hold", "after": 55.0, "toward": "line", "line": "st_hl_cp_dd", "ln": "st_hl_01_dd", "count": 12, "destroyers": 12,
            "rx": 180.0, "rz": 45.0}


def grade(g):
    return {"allowed": True, "tier": {"C": "hard", "B": "hard", "A": "harder", "S": "brutal"}[g],
            "desc": "OPERATION: BEACHHEAD: off the carrier, the bluff, the beachhead, the canisters, the drift mouth.",
            "weights": {"start": {"carrier": 1},
                        "beach": {"armour": 4, "guns": 3, "damaged": {"C": 1, "B": 2, "A": 3, "S": 4}[g]},
                        "supply": {"drop": 1},
                        "push": {"front": 4, "flank": {"C": 2, "B": 3, "A": 3, "S": 4}[g], "counter": {"C": 1, "B": 2, "A": 3, "S": 4}[g]},
                        "rtb": {"fleet": 1}},
            "beta": {"count": {"C": 0.85, "B": 1.0, "A": 1.15, "S": 1.3}[g], "speed": 1.0, "assault": 1.0},
            "director": dict({"tiers": tiers(*TIER_K[g])}, **({"setpiece": SETPIECE} if g in ("A", "S") else {})),
            # the timed holds by grade (MISSION_RULES 4.1: 2:00 at C / B, 2:15 A, 2:30 S; SortieGen's "hold_timer")
            "hold_timer": {"beach_hold": HOLD_T[g], "gate_hold": GATE_T[g] * 0.6, "gate_hold_b": GATE_T[g] * 0.4, "gate_hold2": GATE_T[g], "gate_hold3": GATE_T[g]}, "lz": LZ[g]}


# THE HANGAR AND THE DECK (the Developer 2026-11-04, the playtest: "more atmosphere and tension building on the ship before
# launch, have the walker mechs assault earlier whilst we wait then as they get to work we also fly in"; "a bit more time in
# the ships hangar as the assault begins, pilots talking amongst each other, a low rez cam of the beach head and fighting";
# "need some mission relevant barks, fear from pilots etc, gravity of the mission, maybe a warning to launch now from the ships
# captain"): DECK_HANGAR s in the hangar watching the BEACH FEED (the A-6s going in, surfacing, fighting), the elevators up,
# the pads till DECK_HOLD, the captain's "launch" (SC); the dread under it all (MUSIC_DREAD, Lyria)
DECK_HANGAR = 25.0
# THE 10-LIFT CARRIER AND THE FREE START (the Developer 2026-11-05: "a new TSF carrier ... (do 10)", "start mission with the
# screen off, i launch myself off the carrier with the others", "full player agency"): every machine on its own lift in the
# hangar, the cockpit dark till you power up (I), then yours to walk and launch when you like (scripts/carrier_start.gd THE
# FREE START; the hull tools/blender/tsf_carrier10.py). The old ship and the old scripted start: DECK_MODEL "tsf_carrier",
# DECK_MODE "".
# (the Developer 2026-11-05, a quick test: "go back to the old carrier sequence with the old carrier, but have the first four
# TSFs go up ahead of us on elevator, then we go onto the platform, elevator up, same sequence otherwise": TAKA 5-8 up the
# lifts first, our flight waiting in the hangar bays; DECK_SECOND_FIRST False, the old order. The 10-lift free start:
# DECK_MODEL "tsf_carrier10", DECK_MODE "free".)
DECK_MODEL = "tsf_carrier"
DECK_MODE = ""
DECK_SECOND_FIRST = True
DECK_HOLD = 75.0  # (round 5: the launch at ~75 s)
MUSIC_DREAD = ["res://audio/music/hl_dread.mp3", 0.0, 0.0, 111.0, 0.0, 5.0]  # (111 s: the Lyria dread with three more Lyria sections crossfaded on, the Developer 2026-11-22: "like this track but its a bit short, can lyria do an extended version")  # (round 5: "music is too quiet here")
MUSIC_BEACH = ["res://audio/music/burn_the_horizon_1.mp3", 0.0, 0.0, 232.0, 0.0, 0.0]
# (the ship, the Developer 2026-11-05: "try radio static on the ship during the start of the mission, switching to burn the
# horizon when the attack begins": NDIV-RadioStatic on the carrier, Burn the Horizon from the launch)
MUSIC_SHIP = ["res://audio/music/radio_static.mp3", 0.0, 0.0, 202.0, 0.0, 5.0]
# (the shore battle, the Developer 2026-11-05: "id also like the shore is burning v1 at some point during the main battle on the
# shore, to try it out": a minute into TAKE THE BEACH, crossfading off Burn the Horizon; -2 dB matches its loudness)
# (superseded 2026-11-08 by Landfall, written for clearing the beach; Burn the Horizon now plays in full first: the Developer, "let burn the horizon play in full its a banger, after for the full clearing beach section i want a different song". 0 dB: -15.8 LUFS against Burn's -15.7)
MUSIC_LANDFALL = ["res://audio/music/brass_and_steel.mp3", 0.0, 0.0, 199.4, 0.0, 0.0]  # Landfall out (the Developer's playtest 2026-11-22, beach_hold: "I said remove this song!!!!!"; 2026-11-21 on HORDE's beach: "dont like the music here"): Brass and Steel, as HORDE's beach
# (laid end to end by each line's real length, 1.2 s apart: the 2026-11-04 audio audit found ~190 s of speech crammed into 140,
# lines waiting 6-14 s and five dropped stale, Kagari's launch order among them; three CP lines that said what W1 and the
# captain already say cut. The fleet net (army_net "fleet") fills the gaps under it)
# (round 5, the Developer 2026-11-04: "can you sort the timing out this is so crap, we've done no fighting, nothing has
# happened, the radio spam has been CONSTANT": ~75 s on the ship, the pilots and the captain only; CP and Wadatsumi-1 off the
# main radio, the fleet net under it)
DECK_LINES = [(3.0, "st_hl_sc_hangar"), (10.0, "st_hl_02_hangar"), (16.8, "st_hl_03_hangar"), (20.0, "st_hl_sc_elevators"),
              (27.0, "st_hl_01_hangar"), (34.0, "st_hl_02_hive1"), (41.0, "st_hl_03_hive1"), (45.0, "st_hl_01_hive1"),
              (52.0, "st_hl_02_deck"), (55.0, "st_hl_01_deck"), (62.0, "st_hl_sc_launch"), (68.5, "st_hl_01_launch")]
DECK_CUES = [[1.0, "fleet_fire", True], [1.0, "front_life", True], [1.0, "ally_spawn", "a6"], [1.0, "ally_spawn", "a6_far"],
             [1.0, "ally_spawn", "a10"], [1.0, "fleet_forts", FORT_SHELL_C, FORT_SHELL_R, 0.35],
             [1.5, "ally_order", "a6_gate", "go", A6_POST_E],
             [1.5, "music"] + MUSIC_SHIP,
             # (THE FLEET NET, 1930b600e: the ships' captains, the ops and CIC officers, deck control, planning and orders under
             # the main radio, the Developer 2026-11-04: "have lots of CP background chatter (not just CP's voice, ships
             # captains, other female CP officers) during the ship sequence"; the army's beach net again at the launch)
             [1.0, "army_net", "fleet", 0.25],
             # (the ship's PA: general quarters, the bosun's pipe before the captain's words: CarrierStart's "sfx")
             [0.5, "sfx", "carrier_gq", -2.0], [2.2, "sfx", "carrier_pipe", -4.0], [19.2, "sfx", "carrier_pipe", -4.0],
             [59.5, "sfx", "carrier_gq", -3.0], [61.2, "sfx", "carrier_pipe", -4.0],
             [20.0, "ally_order", "a10", "go", A10_LAND]] + [[t, "say", l] for t, l in DECK_LINES]  # (the A-10s off their deck as the lifts come up: in the beach fight early, the Developer 2026-11-22 "have the a10s arrive earlier to help in the fight")
DECK_CUES.sort(key=lambda c: c[0])  # (by clock time: CarrierStart runs them in order)
# THE BEACH FEED (scripts/beach_feed.gd): the datalink picture on the cockpit's screen while you wait (places: [x, z, m over
# the surface: the sea's out there])
DECK_FEED = {"title": "DATALINK  4TH AMPHIBIOUS BN  BEACH FEED", "shots": [
    {"label": "LANDING CRAFT LCU-2  BOW CAM", "eye": [-200, 9300, 18], "look": [-300, 7700, 12], "fov": 32.0, "drift": 5.0},
    {"label": "WADATSUMI-1  HELMET CAM", "follow": "a6", "fov": 55.0},
    {"label": "OBS DRONE  STRAND WEST", "eye": [-1500, 8350, 70], "look": [-1000, 7650, 0], "fov": 46.0, "drift": 8.0},
    {"label": "WADATSUMI-4  HELMET CAM", "follow": "a6", "fov": 55.0},
    {"label": "OBS DRONE  STRAND EAST", "eye": [1600, 8250, 60], "look": [950, 7600, 0], "fov": 46.0, "drift": -8.0},
    {"label": "OBS DRONE  THE BLUFF", "eye": [300, 7500, 110], "look": [0, 6600, 0], "fov": 50.0, "drift": 10.0}]}
story = json.loads(json.dumps(REF["story"]))
story.update({"title": "TAKA FLIGHT", "flight_name": "TAKA", "debrief_title": "BEACHHEAD", "plan_labels": {},
              # THE DECK START (scripts/zone_fleet.gd / the carrier launch: the elevator up, the pad, lift-off); "air_start"
              # (Story._skip_to: the flight already flying off the bow) is the fallback when there's no deck start
              "air_start": True,
              # THE WAIT ON THE PADS (the Developer 2026-11-04: "right before we launch give a minute or so of tension build up
              # for the player, ship guns fires and tries to thin out the herds. TSFs launch and begin assault, A-6 intruders
              # emerge from water to assist and secure beach head, other assets unload and setup forward positions"): up on the
              # pads ~13 s in, nobody spools till DECK_HOLD; meanwhile the battleships shell the bluff, the A-6s go in under the
              # water, the radio (scripts/carrier_start.gd "deck": clock times from the mission start)
              # THE FULL DECK (the Developer 2026-11-04: "the lore ones have 8 or 10 slots for launching"): every pad the flight
              # leaves free gets another wing's machine, launching with you, peeling away east to the next sector
              "carrier_start": {"at": CARRIER, "heading": 0, "launch_side": "bow", "hangar": DECK_HANGAR, "hold": DECK_HOLD, "deck": DECK_CUES, "feed": DECK_FEED,
                                "escort": {"to": [6500, 6900]}, "model": DECK_MODEL, "mode": DECK_MODE, "second_first": DECK_SECOND_FIRST},
              "fleet": FLEET})

# --- THE LANDING FORCE (Allies; "ally_spawn" brings a wave in): each group rolls off the strand and drives up the bluff to its
# place behind the line; the guns set up on the bluff top. The variants pick the waves ---
def landing(variant):
    w1 = [{"name": "lf_tanks_1", "type": "mbt", "count": 4, "at": [-900, 5900], "face": 0, "formation": "line", "spacing": 60,
           "route": [STRAND_W, [-1300, 6900]], "orders": "hold"},
          {"name": "lf_ifv_1", "type": "ifv", "count": 3, "at": [900, 5950], "face": 0, "formation": "line", "spacing": 55,
           "route": [STRAND_E, [1400, 6900]], "orders": "hold"}]
    w2 = [{"name": "lf_tanks_2", "type": "mbt", "count": 4, "at": [1600, 5900], "face": 0, "formation": "line", "spacing": 60,
           "route": [STRAND_C, [800, 6900]], "orders": "hold"},
          {"name": "lf_ifv_2", "type": "ifv", "count": 3, "at": [-1800, 5950], "face": 0, "formation": "line", "spacing": 55,
           "route": [STRAND_W, [-1600, 6900]], "orders": "hold"},
          # (THE ENGINEERS, the Developer 2026-11-06: "engineers should have their own vehicles and come up along with tanks and
          # IFV's, and the TSA's": they come up the plain with the army, ENG_POST's where the gate's clock starts: gate_wait)
          {"name": "lf_eng", "type": "eng", "count": 3, "at": [300, 5950], "face": 0, "formation": "line", "spacing": 45,
           "route": [STRAND_C, [300, 6900]], "orders": "hold", "held_back": True}]  # (the Developer 2026-11-06: BETA leave them alone till they're sent in, gate_wait)
    w3 = [{"name": "lf_guns", "type": "howitzer", "count": 4, "at": [-600, 6550], "face": 0, "formation": "line", "spacing": 40,
           "route": [STRAND_C, [0, 7000]], "orders": "hold"},
          {"name": "lf_trucks", "type": "truck", "count": 3, "at": [700, 6600], "face": 0, "formation": "line", "spacing": 30,
           "route": [STRAND_C, [400, 7000]], "orders": "hold"},
          {"name": "lf_eng_2", "type": "eng", "count": 2, "at": [100, 6450], "face": 0, "formation": "line", "spacing": 45,  # (the second team, behind the army: gate_wait2)
           "route": [STRAND_C, [100, 7000]], "orders": "hold", "held_back": True}]
    if variant == "armour":
        w2.append({"name": "lf_tanks_3", "type": "mbt", "count": 4, "at": [0, 5950], "face": 0, "formation": "line", "spacing": 60,
                   "route": [STRAND_C, [0, 6900]], "orders": "hold"})
    elif variant == "guns":
        w3.append({"name": "lf_rockets", "type": "mlrs", "count": 3, "at": [500, 6700], "face": 0, "formation": "line", "spacing": 40,
                   "route": [STRAND_E, [600, 7050]], "orders": "hold"})
        w3.append({"name": "lf_spg", "type": "spg", "count": 3, "at": [-1400, 6650], "face": 0, "formation": "line", "spacing": 45,
                   "route": [STRAND_W, [-1300, 7050]], "orders": "hold"})
    elif variant == "damaged":
        w1[0]["wrecked"] = 2  # (a landing craft hit on the way in: two of its tanks burning on the strand)
        w1[0]["at"] = [-1500, 7700]
        w1[0]["route"] = []
        w1[1]["count"] = 2
    return {"wave1": w1, "wave2": w2, "wave3": w3}


# THE A-6s (the A-6 Intruder TSA, Japan: Type-81 Wadatsumi; data/allies.json "a6", a walker: scripts/allies.gd): two groups of
# three go in from ~35 m down, swimming on their hydrojets along the seabed ("swim_speed") (hive_naval: wholly under water from z ~9900, the strand dry from ~7800; the
# hydrojets' "swim_speed" in the deep), break the surface behind the flight as it hits the bluff, wade out and plant up on the
# dry strand (3.5 m/s ashore: ~200 s from the shallows): the landing craft's beaches covered
A6_GROUPS = [{"name": "a6_w", "type": "a6", "count": 3, "at": [-1100, 7900], "face": 0, "formation": "line", "spacing": 120,
              "route": [[-1100, 9500]], "orders": "hold"},
             {"name": "a6_e", "type": "a6", "count": 3, "at": [1150, 7750], "face": 0, "formation": "line", "spacing": 120,
              "route": [[1150, 9100]], "orders": "hold", "pace": 8.0},
             # (the Developer 2026-11-06: "more of the TSA mech guys, at least another 3, and get them to waddle their fat asses up
             # towards the gate for fire support, start em moving very early in the mission": ordered up as they go in, their own
             # A6_GATE_PACE: at the walkers' 5 m/s the 5.7 km takes 19 min and the gate's over by then)
             {"name": "a6_gate", "type": "a6", "count": 4, "at": [1900, 7700], "face": 0, "formation": "line", "spacing": 120,
              "route": [[1900, 9000]], "orders": "hold", "pace": 8.0}]
# (the Developer 2026-11-04: "have more walkers in the distance fighting since its cheap"): two more battalions' worth on the
# beaches either side, 4-6 km off, wading in against their own BETA (FAR_FORMS)
A6_FAR = [{"name": "a6_far_w", "type": "a6", "count": 4, "at": [-5200, 7700], "face": 0, "formation": "line", "spacing": 130,
           "route": [[-5200, 9300]], "orders": "hold", "livery": "sea_grey", "pace": 8.0},
          {"name": "a6_far_e", "type": "a6", "count": 4, "at": [5600, 7750], "face": 0, "formation": "line", "spacing": 130,
           "route": [[5600, 9300]], "orders": "hold", "livery": "sea_grey", "pace": 8.0}]
FAR_FORMS = [{"group": "far_w", "at": [-5200, 7100], "rx": 600.0, "rz": 220.0, "count": 220, "drift": 0.0, "mix": {"tank": 0.85, "warrior": 0.05, "grappler": 0.1}},
             {"group": "far_e", "at": [5600, 7150], "rx": 600.0, "rz": 220.0, "count": 220, "drift": 0.0, "mix": {"tank": 0.85, "warrior": 0.05, "grappler": 0.1}}]
# (THE SHORE FURTHER OUT, the Developer 2026-11-05: "scatter a couple of beta here and there further out across the shore, only
# a few but so its not totally empty, there are fort class around out there but nothing else": a dozen small packs (~15) along
# the coast either side of the landing, behind the water line (shore_z 8000 +- 520), clear of the beach and the far beaches)
SHORE_FAR = (scatter("shore_far", 6, -11000, -3200, 6500, 7400, 90, {"tank": 0.85, "warrior": 0.05, "grappler": 0.1}, 21,
                     r=(70.0, 50.0), avoid=[(-5200, 7100, 1000.0)])
             + scatter("shore_far", 6, 3400, 11000, 6500, 7400, 90, {"tank": 0.85, "warrior": 0.05, "grappler": 0.1}, 22,
                       r=(70.0, 50.0), avoid=[(5600, 7150, 1000.0)]))
BEACHES = [[-1500, 7980], [1800, 7960], [300, 8030], [-600, 8000], [1000, 8020]]
CRAFT_ETA = {"wave1": 110.0, "wave2": 175.0, "wave3": 120.0}
# THE FOB's craft (the Developer 2026-11-05: "at the designated beach landing spot these, fuel trucks, and other vehicles,
# tanks etc want to be unloaded via those landing craft boat so we have a little FOB"): four LCUs beach at the FOB in the
# hold: a tank platoon to guard it, the resupply convoy's trucks in two (LandingCraft "_convoy" cargo: the rig trucks,
# the ammunition truck and the bowser) and the IFVs
FOB_BEACH = [[FOB[0] - 170, 8030], [FOB[0] - 40, 8030], [FOB[0] + 90, 8030], [FOB[0] + 220, 8030]]
FOB_CRAFT = [{"name": "fob_tanks", "type": "mbt", "count": 3, "at": [FOB[0] - 150, FOB[1] - 140], "face": 0, "formation": "line",
              "spacing": 45, "route": [FOB_BEACH[0], [FOB[0] - 150, FOB[1] - 140]], "orders": "hold"},
             {"_convoy": 0, "of": 2}, {"_convoy": 1, "of": 2},
             {"name": "fob_ifv", "type": "ifv", "count": 2, "at": [FOB[0] + 180, FOB[1] - 120], "face": 0, "formation": "line",
              "spacing": 40, "route": [FOB_BEACH[3], [FOB[0] + 180, FOB[1] - 120]], "orders": "hold"}]


def craft_waves():
    out = {}
    for v in ("armour", "guns", "damaged"):
        for k, grp in landing(v).items():
            w = {"beach": [BEACHES[(i + (1 if k == "wave2" else 0)) % len(BEACHES)] for i in range(len(grp))], "eta": CRAFT_ETA[k]}
            if v == "damaged" and k == "wave1":
                w["hit"] = [0]
            out["%s_%s" % (v, k)] = w
    out["fob"] = {"beach": FOB_BEACH, "eta": 50.0}
    return out


mission = {
    "zone": "hive_naval", "weather": "clear", "player_wing": "TAKA", "generated_wing": True, "propellant_capacity": 100.0,
    "steps": ["OFF THE CARRIER", "THE BEACHHEAD", "THE RESTOCK", "THE DRIFT MOUTH", "BACK TO THE SHIP"],
    "briefer": {"name": "COL. KUZE", "portrait": "hq"},
    "params": [["FLIGHT", "Taka Flight: eight TSF in two elements of four (Taka 1-4, Taka 5-8), off the carrier"],
               ["PROPELLANT", "One tank to the beachhead. The fleet fires supply canisters onto it: open one before the push"],
               ["CHAFF", "1 load per pilot (Y)"]],
    "_formations_doc": "THE STRAND and THE BLUFF: BETA already ashore (awake: they come for the flight as it lands); THE APRON'S "
                       "LASER-CLASS (their sight lines reach the water: the low ceiling on the run in); the rolled second group "
                       "(lz); the director's pool parks beyond the Hive. The push variants add the drift mouth's own.",
    "formations": [
        # (LURKING till the flight is ~3 km off the strand: from the apron they'd see the carrier's deck 9 km out, a LASER
        # WARNING in the hangar and the launch's climb capped at 7 m; the ceiling belongs on the run in's last stretch)
        {"group": "apron", "at": LASERS, "rx": 160.0, "rz": 110.0, "count": 90, "lasers": 8, "laser_spread": 70.0, "asleep": True, "lurk": True, "drift": 0.0,
         "mix": {"tank": 0.85, "warrior": 0.05, "grappler": 0.1}},
        {"group": "lz", "at": LZ2, "rx": 140.0, "rz": 100.0, "count": 70, "lasers": 6, "laser_spread": 60.0, "asleep": True, "lurk": True,
         "drift": 0.0, "mix": {"tank": 0.85, "warrior": 0.05, "grappler": 0.1}}] + BEACH_PACKS + BEACH_LASERS + INLAND + FAR_FORMS + SHORE_FAR,
    "allies": [],
    # THE LANDING FORCE's waves, by the beach's variant ("ally_spawn" <variant>_wave<n>: Allies.spawn_group on every machine)
    "allies_later": dict({"%s_%s" % (v, k): grp for v in ("armour", "guns", "damaged") for k, grp in landing(v).items()}, a6=A6_GROUPS, a6_far=A6_FAR, a10=A10_GROUP, fob=FOB_CRAFT,
                        # (debug scene beachhead_engineers: both engineer teams and a TSA group a short way off the gate)
                        eng_test=[{"name": "lf_eng", "type": "eng", "count": 3, "at": [1735, 2800], "face": 0, "formation": "line", "spacing": 45, "orders": "hold", "held_back": True},
                                  {"name": "lf_eng_2", "type": "eng", "count": 2, "at": [1735, 3100], "face": 0, "formation": "line", "spacing": 45, "orders": "hold", "held_back": True},
                                  {"name": "a6_gate", "type": "a6", "count": 2, "at": [2220, 3300], "face": 0, "formation": "line", "spacing": 120, "orders": "hold", "pace": 8.0}]),
    # THE LANDING CRAFT (scripts/landing_craft.gd, cue craft_run): one craft a group, off the fleet, grounding on the strand eta s
    # after the cue (wave 1 and 2 called as the bluff fight starts, wave 3 as the hold does: seen from the horizon in); the
    # damaged roll's first craft is hit on the way in and burns in the shallows (its group never lands)
    "landing_craft": {"from": CARRIER, "speed": 14.0, "waves": craft_waves()},
    "ally_aim": {"near": 500.0, "far": 2200.0, "spread_x": 3.5, "shell_scatter": 0.025},
    # THE RESTOCK (scripts/resupply.gd's supply drop): the FLEET is the battery (the canisters come in over the water; the
    # Laser-class on the apron can burn them, so the flight wants them dead or blinded first)
    "resupply": {"quiet": True,
                 # (THE FOB's reloading frames: the trucks come off the hold's landing craft ("later": the convoy_call) and
                 # drive along the strand to the water line in front of the bluff; four bays, both flights' AI rearm there)
                 "convoy": {"later": True, "rigs": True, "frame": FOB, "yaw": 180.0, "bays": 4,  # (rigs: the telescoping rig trucks, one a bay)
                            # (off the FOB's landing craft (LandingCraft "_convoy" cargo): up from the water to the stands)
                            "route": [[FOB[0] + 30, 7960], [FOB[0] + 30, FOB[1] + 50]],
                            "park": [[FOB[0] + 25, FOB[1] - 20], [FOB[0] + 60, FOB[1] - 20], [FOB[0] + 95, FOB[1] - 20]],
                            "speed": 12.0, "stock_k": 1.0, "ai_reach": 6000.0, "other_wing": True},
                 "drop": {"rounds": 3, "delay": 22.0, "battery": CARRIER, "sigma": 70.0, "wild": 0.12, "fail": 0.05}},
    # THE HEAVY LASER-CLASS on the fleet (the roll's strain, data/sorties/strains.json "hive_landing"; HeavyLaser's ship
    # killer, scripts/fleet_damage.gd its ships): its shots apart, the hits that sink a ship (the first guts her)
    "heavy_ship": HEAVY_SHIP,
    # THE FOB (the Developer 2026-11-05: "lets have the beachhead setup a FOB with resupply frames", "do it right on the
    # beach by the water line"): out of rounds or at bingo while its frames have stock, no recall (story_sortie _dry_drop)
    "fob_rearm": True,
    "ride_home": {"x": 330.0, "z": 7890.0, "name": "THE FOB"},  # (GroundRide: a pilot out of a lost machine taken to the FOB on a passing tank; hand-added 2026-11-09 and lost to a regen, back 2026-11-22: "wheres my rescue pickup vehicle?")
    "hl_calls_scripted": True,  # (the Heavy Laser-class's spot and kill calls are the beats' own: StrainWatch's generic ones were said twice, 2026-11-12)
    "forts": FORTS_FAR + FORTS_FRONT + [{"x": FORT_GATE[0], "z": FORT_GATE[1], "wake_r": 500.0, "goal": ENG_POST, "hunt_r": 350.0}],
    "heavy_lasers": [],  # (none at the start: raised after the beachhead's hold, HL_RAISE)
}

# (THE GATE REWORK, the Developer 2026-11-12: "taking the gate becomes a slog, not really that fun since beta just mass up by the gate ...
# more of a slow trickle of beta since we've done the bulk of the killing now, we just have to hold it whilst the engineers move up,
# maybe keep them safe a bit ... punctuate it with a serious wave, maybe we get despatched to go kill a fort class thats getting near":
# the guard a third of what it was, the hold a trickle with one big wave, and a Fort-class to go and stop mid-hold)
GATE_GUARD = {"front": {"group": "gate", "at": GATE, "rx": 260.0, "rz": 200.0, "count": 110, "drift": 0.0, "asleep": True,
                        "mix": {"grappler": 0.44, "tank": 0.51, "warrior": 0.05}},
              "flank": {"group": "gate", "at": GATE, "rx": 220.0, "rz": 180.0, "count": 90, "drift": 0.0, "asleep": True,
                        "mix": {"tank": 0.69, "grappler": 0.26, "warrior": 0.05}},
              "counter": {"group": "gate", "at": GATE, "rx": 220.0, "rz": 180.0, "count": 90, "drift": 0.0, "asleep": True,
                          "mix": {"tank": 0.69, "grappler": 0.26, "warrior": 0.05}}}

sortie = {
    "_doc": "OPERATION: BEACHHEAD (docs/missions/hive_landing_design.md): the naval Hive landing, phase 1, on THE HIVE (COAST). "
            "Written by tools/sortie/gen_hive_landing.py: edit that and re-run it.",
    "id": "hive_landing",
    "stages": [
        {"id": "start", "name": "OFF THE CARRIER", "variants": ["carrier"]},
        {"id": "beach", "name": "THE BEACHHEAD", "variants": ["armour", "guns", "damaged"]},
        {"id": "supply", "name": "THE RESTOCK", "variants": ["drop"]},
        {"id": "push", "name": "THE DRIFT MOUTH", "variants": ["front", "flank", "counter"]},
        {"id": "rtb", "name": "BACK TO THE SHIP", "variants": ["fleet"]},
    ],
    "abort_stages": ["start", "beach", "supply", "push"],
    "objective": {"kind": "hold", "group": "gate", "_doc": "Done when the drift mouth is held to the end (the cue hunt_done)."},
    "generic_alias": {},
    "weathers": {"clear": 3, "overcast": 3, "dusk": 1, "rain": 1},
    "story": story,
    "mission": mission,
    # THE WAR ROUND YOU (scripts/front_life.gd: the corps' guns, rocket trucks, the line's MG posts, the army net; and the
    # distant flights fighting on the other sectors): the beachhead's line, the BETA's side north
    "front_life": dict({"line": LINE, "front_dir": [0.0, -1.0], "c": LINE_C}, **FRONT_EXTRA),
    "grades": dict({"order": GRADES, "default": "B"}, **{g: grade(g) for g in GRADES}),
    "grade_roll": json.load(open(os.path.join(ROOT, "data", "sorties", "laserjagd_v2", "sortie.json"), encoding="utf-8"))["grade_roll"],
    "briefing_open": [
        {"line": "hl_b_open", "title": "OPERATION: BEACHHEAD", "cam": {"fit": [HIVE, CARRIER], "pad": 1500}, "params": ["FLIGHT"],
         "do": [{"t": "mark", "at": HIVE, "kind": "x", "col": "red", "label": "THE HIVE", "keep": True},
                {"t": "area", "id": "hive", "at": HIVE, "r": 1800, "label": "THE HIVE", "col": "red", "delay": 0.8, "keep": True}]},
        {"line": "hl_b_launch", "title": "THE FLEET - YOU LAUNCH FROM THE CARRIER", "cam": {"fit": [CARRIER, BEACH], "pad": 1200},
         "do": [{"t": "mark", "at": CARRIER, "kind": "base", "label": "THE CARRIER", "keep": True},
                {"t": "route", "id": "run_in", "pts": [START, BEACH, BLUFF], "col": "cyan", "dashed": True, "label": "THE RUN IN: ON THE WATER",
                 "label_at": 0, "delay": 1.0, "secs": 2.0}]},
        {"line": "hl_b_lasers", "title": "LASER-CLASS ON THE APRON - THEY SEE THE WATER", "cam": {"fit": [LASERS, BEACH], "pad": 900},
         "do": [{"t": "area", "id": "lasers", "at": LASERS, "r": 500, "label": "LASER-CLASS", "col": "laser", "delay": 0.6, "keep": True}]},
        {"line": "hl_b_beach", "title": "CLEAR THE BLUFF - HOLD THE BEACHHEAD", "cam": {"fit": [BEACH, LINE_C], "pad": 900},
         "do": [{"t": "area", "id": "bluff", "at": BLUFF, "r": 1000, "label": "BETA ON THE BLUFF", "col": "red", "delay": 0.6},
                {"t": "route", "id": "line", "pts": LINE, "col": "cyan", "label": "THE BEACHHEAD'S LINE", "label_at": 2, "delay": 1.4, "secs": 1.5}]},
        {"line": "hl_b_supply", "title": "THE FLEET RESTOCKS YOU ON THE BLUFF", "cam": {"fit": [DROP, CARRIER], "pad": 900}, "params": ["PROPELLANT"],
         "do": [{"t": "mark", "at": DROP, "kind": "cp", "label": "SUPPLY CANISTERS", "delay": 0.6}]},
        {"line": "hl_b_gate", "title": "THE DRIFT MOUTH - THE WAY IN", "cam": {"fit": [GATE, LINE_C], "pad": 900},
         "do": [{"t": "mark", "at": GATE, "kind": "x", "col": "red", "label": "DRIFT MOUTH (GATE)", "keep": True},
                {"t": "route", "id": "push", "pts": [LINE_C, LASERS, GATE], "col": "cyan", "dashed": True, "label": "THE PUSH", "label_at": 1,
                 "delay": 1.0, "secs": 2.0}]},
    ],
    "briefing_close": [{"line": "hl_b_close", "title": "GO", "params": ["CHAFF"], "secs": 5.0}],
    "director": {
        "_doc": "THE WAVE DIRECTOR (scripts/wave_director.gd): the pool parked beyond the Hive, each wave down the plain (dir: the "
                "BETA's side is north): 'hold' at the beachhead's line, 'gate' at the drift mouth (the engineers' hold).",
        "pool": 5, "count": 180, "destroyers": 0, "rx": 160.0, "rz": 100.0, "mix": {"tank": 0.818, "warrior": 0.05, "grappler": 0.132},
        # (the Developer 2026-11-05: "laser class should periodically also be included in reinforcement waves for constant
        # threats": every 2nd wave formation 2-3 of them, every 4th stream formation 1-2; lurking till launched)
        "lasers_every": 2, "lasers": [2, 3],
        "tiers": tiers(1.0, [0, 1, 2, 4]),
        # THE STREAM (the Developer 2026-11-04: "we want them streaming out not necessarily in huge waves (but sometimes waves),
        # so its a constant low level pressure followed by bursts of higher pressure"): small formations out of the tunnels
        # every 6-11 s under the waves (a pace's "stream"), till ~1500 are awake on the map ("max_total"); the waves are the bursts
        "stream": {"pool": 24, "count": 40, "destroyers": 1, "mix": {"tank": 0.786, "warrior": 0.05, "grappler": 0.164}, "rx": 420.0, "rz": 320.0, "lasers_every": 4, "lasers": [1, 2]},  # (round 2: loose, not balls)
        # ROLL ON (round 6: "beta here just standing around"): a mass idle where it was sent goes for the nearest TSF in 2.5 km
        "roll_on": 2500.0,
        # THE DESTROYER PACKS (round 6, the Developer 2026-11-04: "no destroyers anywhere", "destroyer packs rampaging
        # around"): six Destroyer-class at a time loose on the beachhead, each re-aimed at the TSF nearest it; no CP call
        "packs": {"types": {"rampage": {"pool": 4, "count": 6, "destroyers": 6, "rx": 90.0, "rz": 60.0, "speed": 30.0, "goal": "hunt",
                                        "set_piece": True}},
                  "pace": {"drift": {"first": 40.0, "every": 80.0, "most": 3, "order": ["rampage"]},
                           "beach": {"first": 45.0, "every": 60.0, "most": 2, "order": ["rampage"]},
                           "hold": {"first": 30.0, "every": 50.0, "most": 2, "order": ["rampage"]},
                           "drift_gate": {"first": 30.0, "every": 70.0, "most": 2, "order": ["rampage"]},
                           "counter": {"first": 60.0, "every": 90.0, "most": 1, "order": ["rampage"]}}},
        "cap": 5, "speed": 15.0, "park": PARK, "dir": [0.0, -1.0], "line": LINE_C, "hold": GATE,
        "pace": {
            # THE DRIFT (the Developer 2026-11-04: "its a beta hive not a luxury spa, it should be a FIGHT"): the stream with no
            # waves, on every beat between the holds (the run in, the Heavy Laser-class, the restocks, the push), so the
            # packs keep coming at the beachhead (or the drift mouth) the whole way
            "drift": {"stream": {"every": [8.0, 14.0], "max_alive": 800, "max_total": 1500}, "waves": 0, "toward": "line", "from": "tunnels", "tunnels": TUNNELS_PLAIN},
            "drift_gate": {"stream": {"every": [12.0, 18.0], "max_alive": 300, "max_total": 1700}, "waves": 0, "toward": "hold", "from": "tunnels", "tunnels": TUNNELS_GATE},
            # (the hold between the big moments: a pack every 18-28 s, never more than ~150 about the gate. Its "max_total" (the map's awake
            # count) above the ~1550 still up elsewhere by now (the plain's leftovers): at 1500 nothing at all came, the gate a standing mass)
            # (while the flight's away after the gate's Fort-class: nothing new sent at the engineers)
            "gate_quiet": {"waves": 0, "toward": "hold", "from": "tunnels", "tunnels": TUNNELS_GATE},
            "gate_calm": {"stream": {"every": [18.0, 28.0], "max_alive": 150, "max_total": 1700}, "waves": 0, "toward": "hold", "from": "tunnels", "tunnels": TUNNELS_GATE},
            "beach": {"stream": {"every": [6.0, 11.0], "max_alive": 900, "max_total": 1500}, "max_total": 1500, "first": 25.0, "every": 32.0, "waves": 4, "max_alive": 1300, "toward": "line", "from": "tunnels", "tunnels": TUNNELS_PLAIN,
                      "arrive": [1800.0, 2300.0], "ramp": [0, 1, 1, 2], "charge": 22.0, "charge_to": 500.0,
                      "calls": {}},
            "hold": {"stream": {"every": [6.0, 11.0], "max_alive": 900, "max_total": 1500}, "max_total": 1500, "first": 14.0, "every": 36.0, "waves": 5, "max_alive": 1000, "toward": "line", "from": "tunnels", "tunnels": TUNNELS_PLAIN,
                     "arrive": [2300.0, 2800.0], "ramp": [0, 0, 1, 1, 2],
                     "charge": 24.0, "charge_to": 700.0,
                     "calls": {"3": "st_hl_03_more"}},
            "gate": {"stream": {"every": [18.0, 28.0], "max_alive": 150, "max_total": 1700}, "max_total": 1950, "first": 8.0, "every": 999.0, "waves": 1, "max_alive": 700, "toward": "hold", "from": "tunnels", "tunnels": TUNNELS_GATE,
                     "arrive": [1800.0, 2300.0], "ramp": [1],  # (one serious wave, fought before the Fort-class: ~290 and 3 Destroyer-class at B (tier 3, 540, overran the engineers))
                     "charge": 22.0, "charge_to": 600.0, "calls": {"1": "st_hl_cp_gate_wave"}},
            "counter": {"stream": {"every": [12.0, 18.0], "max_alive": 300, "max_total": 1700}, "max_total": 1950, "first": 40.0, "every": 45.0, "waves": 3, "max_alive": 900, "toward": "hold", "from": "tunnels", "tunnels": TUNNELS_GATE,
                        "arrive": [1800.0, 2300.0], "ramp": [2, 3, 3],
                        "charge": 24.0, "charge_to": 600.0, "calls": {"1": "st_hl_cp_counter"}},
        },
    },
}

start_carrier = {
    "stage": "start", "id": "carrier", "name": "OFF THE CARRIER",
    "about": "The deck launch (the elevator up, the pad, lift-off: story carrier_start), the wing forming over the bow, the run "
             "in on the water under the battleships' shells and the apron's Laser-class (the low ceiling: their sight lines "
             "reach the water), to the strand.",
    "entry": {"mode": "noe"}, "exit": {"mode": "noe", "at": BLUFF},
    "facts": [{"en": "START: OFF THE CARRIER", "ja": "出撃：空母より発艦", "when": "brief"}],
    "points": {"start": START, "start_heading": BEACH, "home": CARRIER},
    "beats": [
        {"id": "start_carrier", "director": "drift", "objective": "OFF THE CARRIER - FORM ON TAKA-1", "key": "FOLLOW TAKA-1 - STAY ON THE WATER",
         "plan_label": "THE STRAND", "waypoint": BEACH, "pilot": "follow", "start": "start", "start_heading": "start_heading",
         "lead": plan(BLUFF, speed=140.0, agl=10.0, end="through", via=[BEACH]),
         # (the apron's Laser-class out FIRST, at the stick's hand-off: the cues run in order, and behind the radio's lines
         # they were lost when the beat ended first, the playtest 2026-11-04: "Laser-class confirmed down" with none ever
         # there; the guns and the A-6s again for an air start, no deck: each runs once)
         "cues": [[0.0, "unlurk", "apron"], [0.0, "unlurk", "lz"],
                  [0.0, "fleet_fire", True], [0.0, "front_life", True], [0.0, "ally_spawn", "a6"], [0.0, "ally_spawn", "a6_far"],
                  [0.0, "ally_spawn", "a10"], [0.0, "ally_order", "a10", "go", A10_LAND],  # (off their deck at once: in the beach fight, the Developer 2026-11-22 "have the a10s arrive earlier to help in the fight")
                  [0.0, "fleet_forts", FORT_SHELL_C, FORT_SHELL_R, 0.35],
                  [0.0, "ally_order", "a6_gate", "go", A6_POST_E],  # (an air start, no deck)
                  [0.0, "music"] + MUSIC_BEACH, [0.0, "army_net", "beach"]],  # (st_hl_01_ceiling dropped: a second "All units, on me, fly low" 26 s after st_hl_01_launch, the Developer's playtest 2026-11-22: "shes saying it AGAIN, exact same line")
         "until": {"arrive": 900.0, "t": 150.0}, "next": "@next"},
    ],
}


def beach_pack(variant):
    # (THE A-6s FOR THE GATE, the Developer 2026-11-04: "some of the TSA mechs should push towards the gate (they are slow so
    # start it early) to kinda help the TSF flight": the east three walk from the beachhead's hold on, 5 m/s, ~19 min to it)
    # (THE ARMY, the Developer 2026-11-05: "have some allied forces a) establish a beach head but also b) start advancing up
    # towards the gate to support the player and TSF wings": the first wave's tanks and IFVs hold the line; the second
    # wave's go up the plain in bounds behind the flight)
    # (the TSA, the Developer 2026-11-05: "the TSA's dig in and guard, other TSA's can then push up and advance further in ...
    # along with tanks": the west A-6s dig in by the FOB, guarding it, the east ones and the second wave push on)
    # (the call that says how the beach ended goes out as it ends, not behind the 34 s cues; queued, never "+": a wait for the
    # radio here would hold the FOB's craft past the convoy_call)
    cues_hold = [[0.0, "fleet_aim", PLAIN_PTS],
                 [0.3, "say_exit", {"kills": "st_hl_cp_thinned", "t": "st_hl_cp_sending", "": "st_hl_cp_cleared"}], [0.6, "say", "st_hl_01_posts"],
                 [20.0, "craft_run", "fob"],  # (THE FOB's four craft: grounding at 70 s, the strand mopped up by then)
                 [34.0, "mop_up", ["strand", "landing"], 6.0],  # (the landing force has the strand by now: what's left of it there finished off)
                 [34.0, "ally_order", "a6_w", "go", [FOB[0] - 150, FOB[1] - 260]],  # (dug in by the FOB, guarding the frames)
                 [0.0, "ally_order", "a10", "go", A10_LINE],
                 [30.0, "ally_order", "lf_tanks_2", "go", [900, 4900]], [0.0, "ally_order", "lf_ifv_2", "go", [500, 5000]],
                 [0.0, "ally_order", "lf_eng", "go", [700, 5100]],
                 [2.0, "ally_order", "a6_e", "go", A6_POST_W], [0.0, "music"] + MUSIC_HOLD,
                 [0.5, "craft_run", variant + "_wave3"],  # (THE LANDING CRAFT, scripts/landing_craft.gd: the third wave off the fleet now)
                 
                 
                 [20.0, "relief", LINE_C, CARRIER, "beach_hold"],  # (MISSION_RULES 4.2: a backup flight off the carrier, inside the hold)
                 [0.0, "front_life", True],
                 [75.0, "convoy_call"],  # (the trucks off the FOB's craft (ramps down at 73 s): up to their stands)
                 [76.0, "ally_order", "a6_far_w", "go", A6_FAR_W_POST], [0.0, "ally_order", "a6_far_e", "go", A6_FAR_E_POST]]  # (their own beaches are done with: up to the line's flanks)
    if variant == "damaged":
        cues_hold.append(["+0.4", "say", "st_hl_02_craft"])
    return {
        "stage": "beach", "id": variant, "name": "THE BEACHHEAD",
        "about": {"armour": "The landing goes in clean, a third tank platoon in the second wave.",
                  "guns": "The landing brings more guns: rockets and self-propelled guns on the bluff top (they fire for the push).",
                  "damaged": "A landing craft hit coming in: two tanks burning on the strand, a thinner first wave; the hold runs longer."}[variant],
        "entry": {"mode": "any"}, "exit": {"mode": "any", "at": LINE_C},
        "facts": [{"en": "OBJECTIVE: CLEAR THE BLUFF, HOLD THE BEACHHEAD", "ja": "目標：崖上を制圧し、橋頭堡を確保せよ", "when": "brief"}],
        "beats": [
            # (ENGAGE, the Developer 2026-11-05: "my flight needs a general 'engage at all' order so they arent just standing
            # still": the lead goes after the nearest pack on the beach ("near:*", story.gd _near_point), not a place)
            {"id": "beach_clear", "objective": "TAKE THE BEACH", "key": "KILL THE BETA ON THE BEACH",
             "waypoint": "near:*", "near_c": [0, 7000], "near_r": 2800.0, "plan_label": "NEAREST PACK", "pilot": "fight",
             "start": BEACH, "start_heading": BLUFF, "lead": plan("@waypoint", speed=110.0, agl=14.0),
             "cues": [[0.0, "unlurk", "apron"], [0.0, "unlurk", "lz"],  # (out already: nothing; a run in cut short: now)
                      [0.0, "unlurk", "beach_l"], [0.0, "wake", "beach_l"],
                      [0.3, "say", "st_hl_01_clear"],
                      [0.5, "craft_run", variant + "_wave1"], [1.0, "craft_run", variant + "_wave2"],
                      [20.0, "ally_order", "a10", "go", A10_LAND],  # (the A-10s off their carrier's deck: ~2 min over the water)
                      [0.0, "music_after"] + MUSIC_LANDFALL],  # (last: a later cue holds the ones after it)  # (seen coming from the fleet the whole way in)
             "director": "beach",  # (THE BEACH ASSAULT, the Developer 2026-11-04: "WAY more fighting in that initial beach head
             # assault, there is virtually no beta there"; "a much bigger battle for the coastline, with waves coming at us")
             # (the Developer 2026-11-05: "taking the bluff objective is a drag ... we should just have a clear some or most of
             # them, not all because its never completed": done at 45 % of the strand and the bluff left (was 12 %), 3 min at most)
             # (round 2, the Developer 2026-11-05: "have a kill X or a Y minutes has passed to progress the mission rather than
             # stall it because there is one asshole tank hidden somewhere, maybe like a good 5 to 7 minute fight on the beach
             # before the heavy laser orders come in": 1000 BETA down or 4 min, then the hold's 2-2.5 min)
             "until": {"kills": 1000, "t": 240.0}, "next": "beach_hold"},
            {"id": "beach_hold", "objective": "HOLD THE BEACHHEAD - THE LANDING FORCE IS COMING ASHORE", "key": "KILL WHAT COMES AT THE BEACH",
             "waypoint": "near:*", "near_c": LINE_C, "near_r": 2200.0, "plan_label": "NEAREST PACK", "pilot": "fight",
             "director": "hold", "start": BLUFF, "start_heading": LINE_C, "lead": plan("@waypoint", speed=110.0, agl=14.0),
             "timer": 150.0,  # (capped by the grade's hold_timer: 2:00 C / B, 2:15 A, 2:30 S)
             "timer_calls": {},
             "cues": cues_hold,
             "until": {"timer": True}, "next": "beach_done"},
            {"id": "beach_done", "director": "drift", "objective": "THE ARMY HAS THE LINE", "key": "FOLLOW TAKA-1",
             "waypoint": LINE_C, "pilot": "follow", "start": LINE_C, "start_heading": DROP, "lead": plan(LINE_C),
             "cues": [[0.0, "unlurk", "apron"], [0.0, "unlurk", "lz"],  # (out already: nothing; a run started later (a debug scene, --beat): now, before the push's "lasers_dead")
                      [0.3, "say", "st_hl_01_ashore"]],
             "until": {"cues": 0.5, "t": 20.0}, "next": "heavy_alarm"},
            # (THE HEAVY LASER-CLASS COME UP: three far off, each a Fort-class in front of it; the first's charge on a ship
            # lands ~13 s in, then CP)
            {"id": "heavy_alarm", "director": "drift", "objective": "THE ARMY HAS THE LINE", "key": "FOLLOW TAKA-1",
             "waypoint": LINE_C, "pilot": "follow", "start": LINE_C, "start_heading": HEAVY_AT, "lead": plan(LINE_C),
             "cues": [[0.0, "heavy_raise", HL_RAISE], [0.0, "wake", "inland"], [0.0, "music_out", 4.0],
                      # (the fleet's guns off the thinned beach onto the Fort-class, the Developer 2026-11-05: "ship artillery
                      # can start shifting targets to the fort class once the main thinning out is done to help out")
                      [2.0, "fleet_forts", FORT_SHELL_C, FORT_SHELL_R, 0.6],
                      [0.0, "ally_order", "lf_tanks_2", "go", [1200, 4300]], [0.0, "ally_order", "lf_ifv_2", "go", [800, 4400]], [0.0, "ally_order", "lf_eng", "go", [1000, 4550]],
                      [14.0, "objective", "HEAVY LASER-CLASS ON THE FLEET", "STAY LOW"],
                      [14.5, "urgent", "st_hl_cp_hl_fleet"]],
             "until": {"cues": 0.5, "t": 30.0}, "next": "kill_heavy"},
            {"id": "kill_heavy", "director": "drift", "objective": "KILL A HEAVY LASER-CLASS",
             "key": "THREE ON THE FLEET - STAY LOW, SHOOT ITS EYE",
             "waypoint": HEAVY_AT, "marker": "near", "marker_r": 400.0, "marker_label": "", "pilot": "fight",
             "start": LINE_C, "start_heading": HEAVY_AT, "lead": plan(HEAVY_AT, speed=130.0, agl=10.0),
             # (the urgency, the Developer 2026-11-05: "more orders to reflect that urgent need to go kill": the orders keep
             # coming while they stand)
             "cues": [[0.0, "music"] + MUSIC_DREAD, [0.3, "say", "st_sx_01_hl"],
                      [30.0, "fleet_aim", "forts", LINE_C, 4500.0], [60.0, "fleet_aim", "forts", LINE_C, 4500.0],
                      [100.0, "fleet_aim", "forts", LINE_C, 4500.0], [140.0, "fleet_aim", "forts", LINE_C, 4500.0],
                      [180.0, "fleet_aim", "forts", LINE_C, 4500.0], [220.0, "fleet_aim", "forts", LINE_C, 4500.0],
                      [40.0, "urgent", "st_rf_cp_hl"],
                      [41.0, "objective", "KILL A HEAVY LASER-CLASS - NOW", "THE SHIPS ARE GOING DOWN"],
                      [85.0, "urgent", "st_hl_cp_fleet_sunk"],
                      [130.0, "objective", "KILL A HEAVY LASER-CLASS - NOW", "THE FLEET CAN'T TAKE MUCH MORE"],
                      [131.0, "urgent", "st_sx_cp_hl_spot"]],
             "until": {"heavy_one": 1, "t": 300.0}, "next": "heavy_done"},
            {"id": "heavy_done", "lulls": nerves("f"), "director": "drift", "objective": "IT'S DOWN - BACK TO THE LINE", "key": "FOLLOW TAKA-1",
             "waypoint": LINE_C, "pilot": "follow", "start": HEAVY_AT, "start_heading": LINE_C, "lead": plan(LINE_C, speed=130.0, agl=10.0),
             "cues": [[0.3, "say", "st_sx_cp_hl_dead"], [0.0, "ally_rearm", "a10"],  # (the A-10s rearmed off the FOB's trucks: dry by now)
                      [0.0, "ally_rearm", "a6_w"], [0.0, "ally_rearm", "a6_e"], [0.0, "ally_rearm", "a6_gate"], [0.0, "ally_rearm", "a6_far_w"], [0.0, "ally_rearm", "a6_far_e"],
                      [25.0, "heavy_kill_rest", "TAKA 5-8 AND THE FLEET'S GUNS: THE OTHER HEAVY LASER-CLASS ARE DOWN"]],
             "until": {"cues": 0.5, "t": 40.0}, "next": "@next"},
        ],
    }


supply_drop = {
    "stage": "supply", "id": "drop", "name": "THE RESTOCK",
    "about": "The fleet fires supply canisters onto the bluff top behind the line (scripts/resupply.gd: the Laser-class on the apron "
             "can burn them; the BETA are drawn to a landed one). Open one, the wing too, then the push.",
    "entry": {"mode": "any"}, "exit": {"mode": "any", "at": DROP},
    "facts": [{"en": "RESTOCK: THE FLEET'S SUPPLY CANISTERS", "ja": "補給：艦隊の補給コンテナ", "when": "brief"}],
    "beats": [
        {"id": "supply_check", "director": "drift", "objective": "THE ARMY HAS THE LINE", "key": "FOLLOW TAKA-1",
         "waypoint": LINE_C, "pilot": "follow", "start": LINE_C, "start_heading": DROP, "lead": plan(LINE_C),
         "until": {"supply": {"low": "fob_call", "ok": "supply_skip", "ammo": SUPPLY_AMMO, "prop": SUPPLY_PROP}, "t": 3.0},
         "next": "supply_skip"},  # (a beat with no "next" is never checked: Story._next; the check answers at once)
        # THE FOB'S FRAMES INSTEAD OF CANISTERS (the Developer 2026-11-05: "yes fob instead of canisters"): the flight flies back
        # to the rig trucks on the strand and through the bays (Resupply "frame_all", THE SEAWALL's divert), then back up the
        # plain. The canisters below are only for a FOB that's gone. The two later restocks, by the gate, stay canisters.
        {"id": "fob_call", "lulls": nerves("a", "b", "g"), "director": "drift", "objective": "RESTOCK AT THE FOB - BACK TO THE STRAND", "key": "FOLLOW TAKA-1 - STAND IN A FRAME BAY",
         "waypoint": FOB, "marker": "near", "marker_r": 150.0, "marker_label": "THE FOB", "pilot": "follow",
         "start": LINE_C, "start_heading": FOB, "lead": plan([FOB[0], FOB[1] - 180], speed=120.0, agl=12.0),
         "cues": [[0.0, "music_out", 10.0], [0.3, "say", "st_hl_cp_fob"], [0.6, "say", "st_hl_01_fob"], [18.0, "frame_all"]],  # (once her order has gone out: timed, the radio's never quiet here)
         "until": {"flight_rearmed": True, "fob_lost": "supply_call", "t": 240.0}, "next": "supply_done"},
        {"id": "supply_skip", "director": "drift", "objective": "STILL STOCKED - ON TO THE PUSH", "key": "FOLLOW TAKA-1",
         "waypoint": LINE_C, "pilot": "follow", "start": LINE_C, "start_heading": LASERS, "lead": plan(LINE_C),
         "cues": [ ["+0.4", "say", "st_hl_01_push"]],  # (CP the report, Kagari the order)
         "until": {"cues": 0.5, "t": 12.0}, "next": "@next"},
        {"id": "supply_call", "lulls": nerves("b", "a", "g"), "director": "drift", "objective": "RESTOCK - CANISTERS INBOUND (ABOUT 90 S)", "key": "THEY COME DOWN ON CHUTES - STAND AT ONE TO OPEN IT",
         "waypoint": DROP, "marker": "near", "marker_r": 500.0, "marker_label": "CANISTERS", "pilot": "fight",
         "start": LINE_C, "start_heading": DROP, "lead": plan(DROP, speed=90.0, agl=12.0),
         # (the Laser-class on the apron see the bluff top: the fleet's AL smoke over them as the canisters come in; all three
         # lased in the 2026-11-04 playtest, "restock got shot down but mission didnt update")
         "cues": [[0.0, "frame_all", False], [0.0, "music_out", 10.0], [0.3, "say", "st_hl_cp_fob_lost"], [0.5, "supply_drop", DROP, 3], ["+0.4", "say", "st_hl_01_supply"],
                  [18.0, "al_rounds", LASERS, 450.0, 3, 0.0], [18.0, "al_rounds", LZ2, 400.0, 2, 0.0]],
         "until": {"drop_secured": 1, "drop_lost": "supply_redrop", "t": 110.0}, "next": "supply_done"},
        {"id": "supply_redrop", "director": "drift", "objective": "RESTOCK - THE FLEET'S FIRING AGAIN", "key": "THEY COME DOWN ON CHUTES - STAND AT ONE TO OPEN IT",
         "waypoint": DROP, "marker": "near", "marker_r": 500.0, "marker_label": "CANISTERS", "pilot": "fight",
         "start": DROP, "start_heading": LASERS, "lead": plan(DROP, speed=90.0, agl=12.0),
         "cues": [[0.3, "say", "st_hl_cp_redrop"], [0.5, "supply_drop", DROP, 3], [0.0, "al_rounds", LASERS, 450.0, 4, 0.0],
                  [16.0, "al_rounds", LASERS, 450.0, 3, 0.0], [16.0, "al_rounds", LZ2, 400.0, 2, 0.0]],
         "until": {"drop_secured": 1, "drop_lost": "supply_failed", "t": 110.0}, "next": "supply_done"},
        {"id": "supply_failed", "director": "drift", "objective": "NO RESTOCK - GO WITH WHAT YOU HAVE", "key": "FOLLOW TAKA-1",
         "waypoint": LINE_C, "pilot": "follow", "start": DROP, "start_heading": LASERS, "lead": plan(LINE_C, speed=90.0),
         "cues": [[0.3, "say", "st_hl_cp_drop_failed"], ["+0.4", "say", "st_hl_01_drop_failed"]],
         "until": {"cues": 0.5, "t": 15.0}, "next": "@next"},
        {"id": "supply_done", "director": "drift", "objective": "RESTOCKED - FORM ON TAKA-1", "key": "FOLLOW TAKA-1",
         "waypoint": LINE_C, "pilot": "follow", "start": DROP, "start_heading": LASERS, "lead": plan(LINE_C, speed=90.0),
         "cues": [[0.0, "frame_all", False], [0.5, "say", "st_hl_01_push"], ["+0.4", "say", "st_hl_03_push"]],
         "until": {"cues": 0.5, "t": 15.0}, "next": "@next"},
    ],
}


def push_pack(variant):
    hunt_cues = [[0.0, "wake", "apron"], [0.0, "wake", "lz"], [0.0, "music"] + MUSIC_PUSH,
                 [0.3, "ally_order", "lf_tanks_1", "go", [1300, 4000]], [0.3, "ally_order", "lf_ifv_1", "go", [1450, 4150]],
                 [0.3, "ally_order", "lf_tanks_2", "go", [1900, 4000]], [0.3, "ally_order", "lf_ifv_2", "go", [1750, 4150]],
                 [0.3, "ally_order", "lf_eng", "go", [1600, 4300]], [0.3, "ally_order", "lf_eng_2", "go", [1000, 4700]], ["+0.3", "say", "st_hl_01_push_order"], ["+0.4", "say", "st_hl_01_lasers"],
                 [0.0, "fleet_aim", APRON_PTS],  # (the shells draw the Laser-class's fire)
                 ]
    if variant == "flank":
        hunt_cues += [[35.0, "wake", "flank"], [35.0, "advance", "flank", LINE_C, 14.0], [36.0, "say", "st_hl_cp_flank"],
                      ["+0.4", "say", "st_hl_02_flank"]]
    # (the guard wakes AT ONCE, the Developer 2026-11-07: "the actual hold at the gate is still very buggy and doesnt seem to progress
    # properly, cant clear it", "teammates not doing anything or reacting, beta moving by unhittable": the 45 s chatter came first and a
    # cue waits for the one before it, so for 45 s the guard slept: the wing won't fight a sleeping formation and nothing could clear it.
    # Woken at once, it met the flight in the air and crushed all three wingmen in 45 s: it wakes as they get there, ~15 s in)
    gate_cues = [[0.0, "music"] + MUSIC_CLIMAX, [0.3, "say", "st_hl_01_gate"], [0.0, "fleet_aim", GATE_PTS],
                 [0.3, "ally_order", "lf_tanks_1", "go", [1350, 2650]], [0.3, "ally_order", "lf_tanks_2", "go", [2120, 2650]],
                 [0.3, "ally_order", "lf_ifv_1", "go", [1500, 2420]], [0.3, "ally_order", "lf_ifv_2", "go", [1970, 2420]],
                 [0.3, "ally_rearm", "a10"], [0.0, "ally_order", "a10", "go", A10_GATE],  # (full again for the gate: rearmed on the strand before they go)
                 [0.0, "ally_rearm", "a6_w"], [0.0, "ally_rearm", "a6_e"], [0.0, "ally_rearm", "a6_gate"],
                 [0.3, "ally_order", "a6_w", "go", [600, 5750]],  # (the restock's over: up from the FOB to the line)
                 [0.3, "ally_order", "lf_eng", "go", ENG_STAGE],
                 [15.0, "wake", "gate"],
                 [45.0, "say", "st_hl_03_hive4"], ["+0.3", "say", "st_hl_01_hive4"]]  # (the push's long quiet: the 2026-11-04 audio audit; last, so it holds nothing up)  # (behind the TSAs till gate_wait sends them in: a full run lost them driving into the guard mid-fight)
    # (THE ENGINEERS' CLOCK, the Developer 2026-11-06: "i didnt see engineers rock up because there was just me fighting there":
    # the hold's timer only runs with them at ENG_POST (gate_wait; their squads get out there: Allies._contact). Lost in the hold,
    # the second team comes up and the clock starts again, once; the second team lost too, the sappers go in on foot.)
    def hold_cues(line):
        out = [[0.0, "say", line], [0.0, "music"] + MUSIC_GATE, ["+0.4", "say", "st_hl_01_engineers"], [15.0, "relief", GATE, LINE_C, "gate_hold"],
               [40.0, "say", "st_hl_02_gate_look"], ["+0.3", "say", "st_hl_03_gate_look"]]
        if variant == "counter":
            out.append([45.0, "say", "st_hl_03_counter"])
        return out
    def hold_beat(bid, line, what, until, nxt="gate_done", cues=None, director=None):
        return {"id": bid, "objective": what, "key": "JUMP MODE - ROUND THE GATE",
                "waypoint": GATE, "marker": "near", "marker_r": 600.0, "marker_label": "DRIFT MOUTH", "pilot": "fight",
                "director": director or ("counter" if variant == "counter" else "gate"), "start": GATE, "start_heading": HIVE, "lead": plan(GATE_POST),
                "timer": 150.0,  # (capped by the grade's hold_timer)
                "timer_calls": {},
                "cues": hold_cues(line) if cues is None else cues,
                "until": until, "next": nxt}
    # THE FORT-CLASS AT THE GATE: halfway through the first team's hold one walks out of the Hive for the engineers (FORT_GATE, its
    # "goal" ENG_POST, "fort_go"); the flight goes out to put it down (the clock keeps running for the engineers), then back to the gate.
    fort_beat = {"id": "gate_fort", "director": "gate_quiet", "objective": "KILL THE FORT-CLASS - IT'S GOING FOR THE ENGINEERS",
                 "key": "OUT TO MEET IT - TAKA-1 LEADS", "waypoint": FORT_MEET, "marker": "near", "marker_r": 500.0, "marker_label": "FORT-CLASS",
                 "pilot": "fight", "start": GATE, "start_heading": FORT_GATE, "lead": plan(FORT_MEET, speed=110.0, agl=14.0),
                 "cues": [[0.0, "fort_go"], [0.3, "urgent", "st_hl_cp_fort_gate"], ["+0.4", "say", "st_hl_01_fort_gate"]],
                 "until": {"fort_down": True, "allies_lost": ["lf_eng", "gate_wait2"], "t": 240.0}, "next": "drift_squad"}
    # THE DRIFT AMBUSH (the Developer 2026-11-13: "this sequence should begin after the fort/laser hunt segment ... as that hunt
    # winds down a TSF squad enters the gate whilst you are still out, report moving in over the radio, and then they suddenly
    # get taken out 1 by 1 rapidly with panicked death barks"; then the flight goes in: the wrecks, the lines, the Alpha
    # Tank-class): scripts/drift_ambush.gd runs it ("drift_squad"; untils squad_lost, in_drift, alpha_gone; the point
    # "drift_cavern" it names in the cavern). The engineers' last stretch (gate_hold_b) is folded into it: SHIDEN going in is
    # the way they marked.
    drift_beats = [
        {"id": "drift_squad", "director": "gate_calm", "objective": "BACK TO THE DRIFT MOUTH", "key": "FOLLOW TAKA-1",
         "waypoint": GATE, "marker": "near", "marker_r": 600.0, "marker_label": "DRIFT MOUTH", "pilot": "follow",
         "start": FORT_MEET, "start_heading": GATE, "lead": plan(GATE_POST, speed=90.0, agl=14.0),
         "cues": [[0.3, "say_exit", {"t": "", "": "st_hl_cp_fort_down"}], [5.0, "drift_squad"], [6.0, "music_out", 10.0]],
         "until": {"squad_lost": True, "t": 240.0}, "next": "drift_in"},
        {"id": "drift_in", "director": "gate_calm", "objective": "INTO THE DRIFT - FIND SHIDEN FLIGHT", "key": "DOWN THE TUNNEL - THE FLIGHT IS WITH YOU",
         "waypoint": "drift_cavern", "marker": "near", "marker_r": 250.0, "marker_label": "SHIDEN FLIGHT", "pilot": "fight",
         "start": GATE, "start_heading": HIVE, "lead": plan(GATE_POST),
         "until": {"in_drift": True, "t": 300.0}, "next": "drift_alpha"},
        {"id": "drift_alpha", "director": "gate_calm", "objective": "SOMETHING IS IN HERE - KILL IT", "key": "IT DODGES YOUR AIM - CATCH IT AS IT COMES",
         "waypoint": "drift_cavern", "pilot": "fight", "start": GATE, "start_heading": HIVE, "lead": plan(GATE_POST),
         "until": {"alpha_gone": True, "t": 420.0}, "next": "drift_done"},
        {"id": "drift_done", "objective": "OUT OF THE DRIFT - BACK TO THE GATE", "key": "FOLLOW TAKA-1",
         "waypoint": GATE, "pilot": "follow", "start": GATE, "start_heading": CARRIER, "lead": plan(GATE_POST),
         "cues": [[0.0, "hunt_done"], [0.0, "mark_end", "S"], [8.0, "say", "st_hl_02_done"]],
         "until": {"cues": 1.0, "t": 30.0}, "next": "@next"},
    ]
    def wait_beat(bid, group, cues, lost):
        return {"id": bid, "lulls": nerves("c"), "director": "drift_gate", "objective": "KEEP THE DRIFT MOUTH OPEN - THE ENGINEERS ARE COMING UP", "key": "JUMP MODE - ROUND THE GATE",
                "waypoint": GATE, "marker": "near", "marker_r": 600.0, "marker_label": "DRIFT MOUTH", "pilot": "fight",
                "start": GATE, "start_heading": HIVE, "lead": plan(GATE_POST), "allies_note": [group, ENG_POST, "ENGINEERS"],
                "cues": cues, "until": {"allies_at": [group, ENG_POST, ENG_R], "allies_lost": [group, lost], "t": 420.0}}
    forms = [GATE_GUARD[variant]]
    if variant == "flank":
        forms.append({"group": "flank", "at": FLANK, "rx": 200.0, "rz": 140.0, "count": 180, "drift": 0.0, "asleep": True,
                      "mix": {"tank": 0.91, "warrior": 0.05, "grappler": 0.04}})
    return {
        "stage": "push", "id": variant, "name": "THE DRIFT MOUTH",
        "about": {"front": "A Grappler-heavy guard sits on the drift mouth: a hard, frontal fight to take it.",
                  "flank": "A Tank-class mass slips round the west flank at the army's line while the flight pushes: go back for it, or trust the army.",
                  "counter": "The gate's guard is thin, but the Hive counterattacks hard while the engineers work."}[variant],
        "entry": {"mode": "any"}, "exit": {"mode": "any", "at": GATE},
        "formations": forms,
        "facts": [{"en": "OBJECTIVE: KILL THE LASER-CLASS, TAKE THE DRIFT MOUTH", "ja": "目標：光線級を排除し、門を確保せよ", "when": "brief"}],
        "beats": [
            {"id": "push_lasers", "lulls": nerves("e", "c", "d"), "director": "drift", "objective": "THE PUSH - KILL THE LASER-CLASS ON THE APRON", "key": "STAY LOW - USE THE GROUND - CHAFF (Y)",
             "waypoint": LASERS, "marker": "near", "marker_r": 600.0, "marker_label": "LASER-CLASS", "pilot": "fight",
             "start": LINE_C, "start_heading": LASERS, "lead": plan(LASERS, speed=110.0, agl=10.0),
             "cues": hunt_cues,
             "until": {"lasers_dead": "apron", "t": 300.0}, "next": "push_lift"},
            {"id": "push_lift", "lulls": nerves("h"), "director": "drift_gate", "objective": "THE CEILING'S UP - TO THE DRIFT MOUTH", "key": "FOLLOW TAKA-1 - FULL BOOST",
             "waypoint": GATE, "pilot": "follow", "start": LASERS, "start_heading": GATE, "lead": plan(GATE, speed=150.0, agl=40.0, end="through"),
             "cues": [[0.0, "say", "st_hl_cp_ceiling"], ["+0.3", "say", "st_hl_02_ceiling"], ["+0.4", "say", "st_hl_01_jump"], ["+0.6", "say", "st_hl_02_hive3"]],
             "until": {"arrive": 900.0, "t": 60.0}, "next": "lift_supply"},
            # (a restock check before the gate too: the 2026-11-04 run ran dry in the gate fight before gate_supply came)
            {"id": "lift_supply", "director": "drift_gate", "objective": "THE CEILING'S UP - TO THE DRIFT MOUTH", "key": "FOLLOW TAKA-1",
             "waypoint": GATE, "pilot": "follow", "start": LASERS, "start_heading": GATE, "lead": plan(GATE, speed=110.0, agl=14.0),
             "until": {"supply": {"low": "lift_restock", "ok": "push_gate", "ammo": SUPPLY_AMMO, "prop": SUPPLY_PROP}, "t": 3.0},
             "next": "push_gate"},
            {"id": "lift_restock", "director": "drift_gate", "objective": "RESTOCK BEFORE THE GATE - CANISTERS INBOUND", "key": "THEY COME DOWN ON CHUTES - STAND AT ONE TO OPEN IT",
             "waypoint": LIFT_DROP, "marker": "near", "marker_r": 450.0, "marker_label": "CANISTERS", "pilot": "fight",
             "start": LASERS, "start_heading": LIFT_DROP, "lead": plan(LIFT_DROP, speed=90.0, agl=12.0),
             "cues": [[0.5, "supply_drop", LIFT_DROP, 3], [16.0, "al_rounds", LZ2, 400.0, 2, 0.0]],
             "until": {"drop_secured_new": 1, "drop_lost": "lift_failed", "t": 90.0}, "next": "push_gate"},
            {"id": "lift_failed", "director": "drift_gate", "objective": "NO RESTOCK - ON TO THE GATE", "key": "FOLLOW TAKA-1",
             "waypoint": GATE, "pilot": "follow", "start": LASERS, "start_heading": GATE, "lead": plan(GATE_POST, speed=110.0, agl=14.0),
             "cues": [[0.3, "say", "st_hl_cp_drop_failed"]], "until": {"cues": 0.5, "t": 12.0}, "next": "push_gate"},
            {"id": "push_gate", "director": "drift_gate", "objective": "TAKE THE DRIFT MOUTH", "key": "CLEAR THE GATE",
             "waypoint": GATE, "marker": "near", "marker_r": 500.0, "marker_label": "DRIFT MOUTH", "pilot": "fight",
             "start": LASERS, "start_heading": GATE, "lead": plan(GATE_POST, speed=110.0, agl=14.0),
             "cues": gate_cues,
             # (40% of the guard left, or 3 min: in every autopilot run the 20% never came and it ran the whole 4 min)
             "until": {"cleared": ["gate", 0.4], "t": 180.0}, "next": "gate_supply"},
            {"id": "gate_supply", "director": "drift_gate", "objective": "TAKE THE DRIFT MOUTH", "key": "CLEAR THE GATE",
             "waypoint": GATE, "pilot": "fight", "start": GATE, "start_heading": HIVE, "lead": plan(GATE_POST),
             "until": {"supply": {"low": "gate_restock", "ok": "gate_wait", "ammo": SUPPLY_AMMO, "prop": SUPPLY_PROP}, "t": 3.0},
             "next": "gate_wait"},
            {"id": "gate_restock", "director": "drift_gate", "objective": "RESTOCK - CANISTERS INBOUND BEHIND THE GATE", "key": "THEY COME DOWN ON CHUTES - STAND AT ONE TO OPEN IT",
             "waypoint": GATE_DROP, "marker": "near", "marker_r": 450.0, "marker_label": "CANISTERS", "pilot": "fight",
             "start": GATE, "start_heading": GATE_DROP, "lead": plan(GATE_DROP, speed=90.0, agl=12.0),
             "cues": [[0.5, "supply_drop", GATE_DROP, 3], ["+0.3", "say", "st_hl_01_supply_gate"]],
             "until": {"drop_secured_new": 1, "drop_lost": "gate_failed", "t": 90.0}, "next": "gate_wait"},
            {"id": "gate_failed", "director": "drift_gate", "objective": "NO RESTOCK - HOLD THE GATE", "key": "JUMP MODE - ROUND THE GATE",
             "waypoint": GATE, "pilot": "fight", "start": GATE, "start_heading": HIVE, "lead": plan(GATE_POST),
             "cues": [[0.3, "say", "st_hl_cp_drop_failed"]], "until": {"cues": 0.5, "t": 12.0}, "next": "gate_wait"},
            dict(wait_beat("gate_wait", "lf_eng", [[0.0, "ally_order", "lf_eng", "expose"], [0.0, "ally_order", "lf_eng", "go", ENG_POST], [0.3, "say", "st_hl_cp_eng_coming"]], "gate_wait2"), next="gate_hold"),
            hold_beat("gate_hold", "st_hl_cp_engineers", "HOLD THE DRIFT MOUTH - THE ENGINEERS ARE MARKING THE WAY IN", {"timer": True, "allies_lost": ["lf_eng", "gate_wait2"]}, nxt="gate_fort"),
            fort_beat,
            *drift_beats,
            hold_beat("gate_hold_b", "", "HOLD THE DRIFT MOUTH - THE ENGINEERS ARE NEARLY THROUGH", {"timer": True, "allies_lost": ["lf_eng", "gate_wait2"]},
                      cues=[[0.3, "say_exit", {"t": "", "": "st_hl_cp_fort_down"}]], director="gate_calm"),
            dict(wait_beat("gate_wait2", "lf_eng_2", [[0.0, "ally_order", "lf_eng_2", "expose"], [0.0, "ally_order", "lf_eng_2", "go", ENG_POST], [0.3, "urgent", "st_hl_cp_eng_lost"]], "gate_hold3"), next="gate_hold2"),
            hold_beat("gate_hold2", "st_hl_cp_eng_second", "HOLD THE DRIFT MOUTH - THE SECOND TEAM IS MARKING THE WAY IN", {"timer": True}, director=None if variant == "counter" else "gate_calm"),
            hold_beat("gate_hold3", "st_hl_cp_eng_none", "HOLD THE DRIFT MOUTH - THE ARMY'S SAPPERS ARE GOING IN ON FOOT", {"timer": True}, director=None if variant == "counter" else "gate_calm"),
            {"id": "gate_done", "objective": "THE DRIFT MOUTH IS OURS", "key": "FOLLOW TAKA-1",
             "waypoint": GATE, "pilot": "follow", "start": GATE, "start_heading": CARRIER, "lead": plan(GATE_POST),
             "cues": [[0.0, "hunt_done"], [0.0, "mark_end", "S"], [0.3, "say", "st_hl_cp_done"], ["+0.4", "say", "st_hl_01_done"],
                      ["+0.4", "say", "st_hl_02_done"], [5.0, "music_out", 8.0]],
             "until": {"cues": 0.5, "t": 25.0}, "next": "@next"},
        ],
    }


HOME = plan("home", speed=140.0, agl=12.0, end="through")
rtb_fleet = {
    "stage": "rtb", "id": "fleet", "name": "BACK TO THE SHIP",
    "about": "Back out over the water to the carrier; the army holds the beachhead and the drift mouth for phase 2.",
    "entry": {"mode": "any"}, "exit": {"mode": "any"},
    "beats": [
        {"id": "rtb_fleet", "objective": "RTB - THE CARRIER", "key": "FOLLOW TAKA-1 - BACKSPACE: SKIP TO THE DEBRIEF", "waypoint": "home",
         "pilot": "follow", "start": "@prev_exit", "start_heading": "home", "lead": HOME,
         "cues": [[1.0, "say", "st_hl_01_rtb"], ["+1.0", "say", "st_hl_02_rtb"], ["+0.5", "winddown", 30.0, 45.0],
                  ["+0.5", "deck_recover"]],  # (THE DECK LANDING, scripts/deck_recovery.gd: in from astern, the crew take you, down the elevator)
         "until": {"winddown": True, "on_deck": True, "t": 240.0}, "next": "rtb_end"},
        {"id": "rtb_end", "objective": "RTB - THE CARRIER", "key": "FOLLOW TAKA-1", "waypoint": "home", "pilot": "follow",
         "start": "@prev_exit", "start_heading": "home", "lead": HOME, "cues": [[0.0, "end_sortie", 1.0]]},
        {"id": "rtb_abort", "objective": "WITHDRAW - BACK TO THE SHIP", "key": "FOLLOW TAKA-1 - NOE, HOME", "waypoint": "home", "pilot": "follow",
         "start": "@prev_exit", "start_heading": "home", "lead": HOME,
         "cues": [[0.0, "mark_end", "X"], [0.0, "music_cut"], ["+0.4", "say", "st_hl_cp_abort"], ["+0.5", "winddown", 30.0, 45.0],
                  ["+0.5", "deck_recover"]],
         "until": {"winddown": True, "on_deck": True, "t": 240.0}, "next": "rtb_end"},
    ],
}

template = {
    "id": "hive_landing",
    "name": "OPERATION: BEACHHEAD",
    "board_art": "res://assets/board/refugee_evac.png",
    "name_ja": "橋頭堡確保作戦",
    "difficulty": "B", "difficulty_name": "HARD", "simulation": False, "order": 6, "category": "sortie",
    "obsolete": True,
    "_obsolete_doc": "Off the board (the Developer 2026-12-11: \"remmove the beachhead non-horde version as thats now obsolete\"). Kept in place, not archived: HIVE BEACH: HORDE builds on its sortie (base), and --mission=hive_landing and its debug scenes still fly it.",
    "_doc": "OPERATION: BEACHHEAD (docs/missions/hive_landing_design.md): the naval Hive landing, phase 1 (the Hive assault proper is "
            "phase 2, not built). Its grade is rolled and hidden, like LASERJAGD. Written by tools/sortie/gen_hive_landing.py.",
    "sortie": "hive_landing",
    "zone": "hive_naval", "zones": {"hive_naval": 1},
    "player_wing": "TAKA",
    # (the Developer 2026-11-05: "no idle banter for this mission, it should specifically be banter about the upcoming
    # mission and how dangerous / scared people are / nervous": the generic lull banter off; mission nerves lines later)
    "idle_banter": False,
    "radio_alias": {"cp_down_four": ["cp_down_four_{flight}", "cp_down_four_taka"], "signal_lost_04": ["signal_lost_04_{flight}", "signal_lost_04_taka"], "grief_01a": ["grief_01b"]},
    "description": "Launch from the carrier and go in low over the water under the battleships' guns. Clear the bluff over the beach, "
                   "hold it while the landing force comes ashore, restock from the fleet's canisters, then push inland, kill the "
                   "Laser-class and take a drift mouth: the way into the Hive for the assault to come.",
}

# --- THE LINES (text: recorded later, one-take sessions, docs/voices.md). Natural, full speech (MISSION_RULES 6.5).
# RADIO: id -> (speaker, tags, ja, en[, say]); BRIEF: id -> (tags, ja, en[, say]); say: the reading given to the voice. ---
RADIO = {
    "st_hl_cp_launch": ("CF", "[crisp] [urgent]", "タカ小隊、発艦を確認。戦艦が崖への砲撃を始めた。",
        "Taka Flight, you're clear of the deck. The battleships have opened up on the bluff.",
        "タカ小隊、はっかんを確認。戦艦ががけへの砲撃を始めた。"),
    "st_hl_01_launch": ("01", "[focused] [determined]", "全機、私に続け。海面すれすれ、全速で行く。上陸艇が来る前に、あの崖を取るわよ。",
                        "All units, on me. Right down on the water, full boost. We take that bluff before the landing craft get there.",
                        "全機、私に続け。海面すれすれ、全速で行く。じょうりく艇が来る前に、あのがけを取るわよ。"),
    "st_hl_02_water": ("02", "[quiet] [awed]", "あれがハイヴ…ここからでも見える。なんて大きさ…",
                       "That's the Hive... you can see it all the way out here. It's enormous."),
    "st_hl_03_water": ("03", "[tense] [fast] [urgent]", "見るな、浜を見ろ。あたしたちが取るのはあっちだ。",
                       "Don't look at it. Look at the beach. That's the part we actually have to take."),
    # --- THE HANGAR AND THE DECK (2026-11-04 playtest round 2): SC the carrier's captain, W1 the A-6 battalion's lead ---
    "st_hl_sc_hangar": ("SC", "[commanding] [tense]", "艦長より達する。総員配置につけ。飛行甲板員、戦術機の揚げ降ろしに備えよ。",
                        "This is the captain. All hands to battle stations. Flight deck crews, stand by to bring the TSFs up.",
                        "艦長よりたっする。総員配置につけ。飛行かんぱんいん、戦術機のあげおろしに備えよ。"),
    "st_hl_cp_hangar_hold": ("CF", "[calm] [tense]", "タカ小隊、格納庫で待機。まず艦隊が浜を叩く。海神がその後に続く。お前たちの出番はその次だ。",
                             "Taka Flight, hold in the hangar. The fleet goes to work on the beach first, and the Wadatsumi go in behind the shells. You're after them.",
                             "タカ小隊、かくのうこで待機。まず艦隊が浜を叩く。わだつみがその後に続く。お前たちの出番はその次だ。"),
    "st_hl_w1_going": ("W1", "[tense] [urgent]", "海神一番より全機。潜航、潜航。海底を歩いて行く。浮上するまで撃つな。",
                       "Wadatsumi One to all units. Dive, dive. We walk it in along the bottom. Weapons tight until we surface.",
                       "わだつみいちばんより全機。せんこう、せんこう。海底を歩いて行く。浮上するまで撃つな。"),
    "st_hl_cp_feed": ("CF", "[measured]", "浜の映像をそちらの画面に回す。よく見ておけ。あれがお前たちの戦場だ。",
                      "I'm putting the beach feed on your screens. Take a good look. That's the ground you're going to be fighting on."),
    "st_hl_02_hangar": ("02", "[quiet] [scared]", "あんなに…浜がBETAで埋まってる。あそこに降りるんですか…？",
                        "There's so many... the whole beach is covered in them. We're really landing in that...?",
                        "あんなに…浜がベータで埋まってる。あそこに降りるんですか…？"),
    "st_hl_03_hangar": ("03", "[tense] [low]", "降りるさ。海神が先に行ってくれてる。あいつらを見殺しにはできない。",
                        "We are. The Wadatsumi are already going in ahead of us. We're not leaving them out there alone.",
                        "降りるさ。わだつみが先に行ってくれてる。あいつらを見殺しにはできない。"),
    "st_hl_01_hangar": ("01", "[steady] [firm]", "地形を今のうちに頭に叩き込んでおきなさい。向こうに着いたら、見てる暇なんてないわよ。",
                        "Learn the ground now, while you can. Once we're over there, you won't have time to look."),
    "st_hl_sc_elevators": ("SC", "[commanding]", "タカ小隊、エレベーター上げ。格納庫甲板、退避せよ。",
                           "Taka Flight, elevators coming up. Hangar deck, clear the lifts.",
                           "タカ小隊、エレベーターあげ。かくのうこかんぱん、たいひせよ。"),
    "st_hl_w1_up": ("W1", "[shouting] [urgent]", "海神一番、浮上！撃ち方始め！浜を掃除しろ、ボートの道を開けるんだ！",
                    "Wadatsumi One, surfacing! Weapons free, weapons free! Sweep that beach, clear a way for the boats!",
                    "わだつみいちばん、浮上！撃ち方はじめ！浜を掃除しろ、ボートの道を開けるんだ！"),
    "st_hl_w1_ashore": ("W1", "[shouting] [desperate]", "海神、浜に上がった！数が多すぎる、囲まれてる！戦術機はまだか！",
                        "Wadatsumi's on the strand! There's too many of them, they're all over us! Where are the TSFs?!",
                        "わだつみ、浜に上がった！数が多すぎる、囲まれてる！戦術機はまだか！"),
    "st_hl_03_gravity": ("03", "[quiet] [grim]", "この浜が落ちたら、次の上陸なんてねえぞ。分かってんだろ、みんな。",
                         "If this beach doesn't hold, there won't be another landing. Everyone knows that, right?",
                         "この浜が落ちたら、次の上陸なんてねえぞ。分かってんだろ、みんな。"),
    "st_hl_01_gravity": ("01", "[firm] [quiet]", "分かってる。だから、落とさせない。",
                         "We know. So we don't let it fall."),
    "st_hl_sc_launch": ("SC", "[shouting] [urgent]", "タカ小隊、発艦せよ、発艦せよ！海神がやられている、今すぐ出ろ！",
                        "Taka Flight, launch, launch, launch! The Wadatsumi are getting torn apart out there, go now!",
                        "タカ小隊、はっかんせよ、はっかんせよ！わだつみがやられている、今すぐ出ろ！"),
    "st_hl_cp_beach_wave": ("CF", "[urgent]", "平原から新手！ハイヴが浜に群れを送り込んでくる！",
                            "More coming down off the plain! The Hive's sending everything it has at the beach!"),
    "st_hl_cp_supply_skip": ("CF", "[measured]", "補給は後に回す。弾も推進剤もまだ足りている。",
        "We'll hold the canisters back for now. Your rounds and fuel still look good.",
        "補給は後に回す。弾も推進剤もまだ足りている。"),
    "st_hl_cp_supply_gate": ("CF", "[urgent]", "門の後ろに補給コンテナを撃ち込む！",
        "Supply canisters are coming in behind the gate!",
        "もんの後ろに補給コンテナを撃ち込む！"),
    # --- ROUND 4 (2026-11-04 playtest): Kagari gives the orders, CP reports; the restock's second salvo / failure; the nerves ---
    "st_hl_01_apron_gap": ("01", "[urgent] [commanding]", "奴らは砲弾を狙ってる。今が隙よ！行って、行って！",
                           "They're going for the shells. That's our gap! Go, go!"),
    "st_hl_01_push_order": ("01", "[firm] [commanding]", "タカ一から四、私に続け。エプロンの光線級を叩く。五から八、西の群れは任せたわよ。全機、低く、速く。",
                            "Taka One to Four, on me. We take the Laser-class on the apron. Five to Eight, the western group is yours. Everyone, low and fast.",
                            "タカ、いちからよん、私に続け。エプロンのこうせんきゅうを叩く。ごからはち、西の群れは任せたわよ。全機、低く、速く。"),
    "st_hl_01_supply_gate": ("01", "[urgent] [commanding]", "一機ずつ下がって補給。残りは援護！門を空けるな！",
                             "Fall back one at a time and restock. Everyone else, cover them! Don't leave the gate open!",
                             "いっきずつ下がって補給。残りは援護！もんを空けるな！"),
    "st_hl_cp_redrop": ("CF", "[urgent] [tense]", "一斉射が全部焼かれた。艦隊がもう一度撃つ。今度は煙幕の下だ。",
                        "They burned the whole salvo. The fleet's firing again, under smoke this time.",
                        "いっせいしゃが全部焼かれた。艦隊がもう一度撃つ。今度は煙幕の下だ。"),
    "st_hl_cp_drop_failed": ("CF", "[grim] [tense]", "一発も届かなかった。今ある分でやるしかない。",
                             "Nothing got through. You'll have to go on with what you've got."),
    "st_hl_01_drop_failed": ("01", "[firm] [steady]", "聞いたわね。弾は分け合って、一発も無駄にしないこと。",
                             "You heard her. Share out what you've got, and make every round count."),
    "st_hl_02_hive1": ("02", "[quiet] [scared]", "…ハイヴに入って、生きて帰ってきた人って、いるんですか。",
                       "...Has anyone ever gone into a Hive and come back out?"),
    "st_hl_03_hive1": ("03", "[low] [grim]", "少なくとも、俺たちは聞いたことがない。",
                       "Not that anyone's ever told us."),
    "st_hl_01_hive1": ("01", "[steady] [warm]", "今日は入らない。私たちは、入る人たちのために扉を開けるだけ。",
                       "We're not going in today. We're opening the door for the people who will."),
    # (THE NERVES, the Developer 2026-11-05: "banter about the upcoming mission and how dangerous / scared people are / nervous"; lulls: NERVES)
    "st_hl_bt_a_02": ('02', '[quiet] [shaky]', '出撃前に、遺書を書き直したんです。これで三回目です。',
        "I rewrote my will before we launched. That's the third time now.",
        'しゅつげきまえに、いしょをかきなおしたんです。これでさんかいめです。'),
    "st_hl_bt_a_03": ('03', '[low] [grim]', '三回も書くことが残ってるだけ、まだましだろ。あたしはもう書くのをやめたよ。',
        "At least you've still got something left to say. I stopped writing mine.",
        'さんかいもかくことがのこってるだけ、まだましだろ。あたしはもうかくのをやめたよ。'),
    "st_hl_bt_b_02": ('02', '[quiet] [scared]', '隊長は、怖くないんですか。',
        "Lead... aren't you scared?",
        'たいちょうは、こわくないんですか。'),
    "st_hl_bt_b_01": ('01', '[steady] [tense]', '怖いわよ。怖いと思わなくなったら、その時は私に言いなさい。そっちのほうが危ないから。',
        "Of course I'm scared. If you ever stop feeling it, come and tell me, because that's when you're in danger.",
        'こわいわよ。こわいとおもわなくなったら、そのときはわたしにいいなさい。そっちのほうがあぶないから。'),
    "st_hl_bt_c_02": ('02', '[quiet] [nervous]', '静かになると、余計に怖いです。',
        "It's even scarier when it goes quiet.",
        'しずかになると、よけいにこわいです。'),
    "st_hl_bt_c_03": ('03', '[tense] [low]', '分かるが、気を抜くなよ。あいつらが静かな時は、次に来る前触れだ。',
        "I know, but don't drop your guard. When they go quiet, it means there's more on the way.",
        'わかるが、きをぬくなよ。あいつらがしずかなときは、つぎにくるまえぶれだ。'),
    "st_hl_bt_d_03": ('03', '[tense] [grim]', 'ハイヴの奥まで攻め込むなんて、正気の沙汰じゃねえぞ。それを、あたしたちがやるのか。',
        "Pushing this far up to a Hive is insane. And we're the ones doing it?",
        'はいぶのおくまでせめこむなんて、しょうきのさたじゃねえぞ。それを、あたしたちがやるのか。'),
    "st_hl_bt_d_01": ('01', '[firm] [tense]', '誰かが先へ進まなければ、何も変わらないでしょう。今は目の前のことに集中しなさい。',
        "Nothing changes unless somebody goes first. Now keep your mind on what's in front of you.",
        'だれかがさきへすすまなければ、なにもかわらないでしょう。いまはめのまえのことにしゅうちゅうしなさい。'),
    "st_hl_bt_e_02": ('02', '[scared] [shaky]', '光線級の下を飛ぶたびに、今度こそ終わりだって思ってしまうんです。',
        'Every time we fly under the Laser-class, I think this is the one that ends it.',
        'こうせんきゅうのしたをとぶたびに、こんどこそおわりだっておもってしまうんです。'),
    "st_hl_bt_e_03": ('03', '[tense] [low]', 'みんなそう思ってるよ。それでも飛ぶしかねえんだ。',
        "We all think that. We fly anyway, there's nothing else for it.",
        'みんなそうおもってるよ。それでもとぶしかねえんだ。'),
    "st_hl_bt_f_02": ('02', '[quiet] [shaken]', 'あのボートに乗ってた人たち、今朝、食堂で隣に座ってたんです。',
        'The people on that boat were sitting next to me in the mess this morning.',
        'あのぼーとにのってたひとたち、けさ、しょくどうでとなりにすわってたんです。'),
    "st_hl_bt_f_03": ('03', '[low] [grim]', '……名前は聞くな。知ってると、あとがきついぞ。',
        "...Don't go asking their names. It's harder afterwards if you know them.",
        '……なまえはきくな。しってると、あとがきついぞ。'),
    "st_hl_bt_g_03": ('03', '[tense] [low]', '整備の連中、今日は何機戻ってくるか賭けてたぞ。',
        'The ground crews were betting on how many of us come back today.',
        'せいびのれんちゅう、きょうはなんきもどってくるかかけてたぞ。'),
    "st_hl_bt_g_02": ('02', '[scared] [nervous]', 'そんな……何機って言ってたんですか。',
        'They were...? How many did they say?',
        'そんな……なんきっていってたんですか。'),
    "st_hl_bt_g_03b": ('03', '[grim] [low]', '聞かなかったよ。あたしだって、そんなことは聞きたくねえ。',
        "I didn't ask. I don't want to hear that any more than you do.",
        'きかなかったよ。あたしだって、そんなことはききたくねえ。'),
    "st_hl_bt_h_02": ('02', '[quiet] [scared]', 'あんな相手に、本当に勝てるんでしょうか。',
        'Can we really beat something like that?',
        'あんなあいてに、ほんとうにかてるんでしょうか。'),
    "st_hl_bt_h_01": ('01', '[steady] [firm]', '今日は今日を切り抜ければいいのよ。明日の心配は、生きて帰ってからにしなさい。',
        "We only have to get through today. Worry about tomorrow once you're back alive.",
        'きょうはきょうをきりぬければいいのよ。あしたのしんぱいは、いきてかえってからにしなさい。'),
    "st_hl_02_hive2": ("02", "[quiet] [shaky]", "あの下に何がいるのか、ずっと考えちゃうんです…",
                       "I keep thinking about what's down there, under all of that..."),
    "st_hl_02_hive3": ("02", "[awed] [scared]", "大きすぎる…あんなのが、生きてるなんて…",
                       "It's so big... how can something that big be alive?"),
    "st_hl_03_hive4": ("03", "[tense] [low]", "殺しても殺しても、あれがまた産むんだろ。",
                       "Every one we kill, that thing just makes more. Doesn't it."),
    "st_hl_01_hive4": ("01", "[firm]", "なら、産むより速く殺すだけよ。",
                       "Then we kill them faster than it makes them."),
    "st_hl_02_gate_look": ("02", "[scared] [whisper]", "地面が…中で何か、息をしてる…",
                           "The ground... something in there is breathing..."),
    "st_hl_03_gate_look": ("03", "[tense] [urgent]", "中を見るな。自分の担当だけ見てろ！",
                           "Don't look in there. Watch your own sector!"),
    "st_hl_cp_deck_hold": ("CF", "[calm] [tense]", "タカ小隊、発艦位置でそのまま待機。まず戦艦が崖を叩く。群れを削ってから、お前たちを出す。",
                           "Taka Flight, hold on the pads. The battleships are going to work over the bluff first. We'll thin out the herd before we send you in.",
                           "タカ小隊、はっかん位置でそのまま待機。まず戦艦ががけを叩く。群れを削ってから、お前たちを出す。"),
    "st_hl_cp_deck_a6": ("CF", "[measured] [tense]", "海神大隊、潜航開始。A-6が海底を歩いて浜へ向かう。お前たちのすぐ後ろから上がってくるぞ。",
                         "The Wadatsumi battalion is going under. The A-6s are walking in along the seabed, and they'll come up onto the strand right behind you.",
                         "わだつみ大隊、せんこう開始。エーシックスが海底を歩いて浜へ向かう。お前たちのすぐ後ろから上がってくるぞ。"),
    "st_hl_02_deck": ("02", "[quiet] [nervous] [shaky]", "…手の震えが止まらない。",
                      "...My hands won't stop shaking."),
    "st_hl_01_deck": ("01", "[steady] [warm] [firm]", "震えててもいい。今は砲撃だけ見てなさい。出る時は一気に行くわよ。",
                      "That's all right, let them shake. Just watch the guns. When we go, we go fast.",
                      "ふるえててもいい。今は砲撃だけ見てなさい。出る時は一気に行くわよ。"),
    "st_hl_cp_deck_30": ("CF", "[crisp] [urgent]", "発艦まで三十秒。甲板要員、パッドから退避しろ。",
                         "Thirty seconds to launch. Deck crews, clear the pads.",
                         "はっかんまで三十秒。かんぱんよういん、パッドからたいひしろ。"),
    "st_hl_cp_a6_up": ("CF", "[urgent] [relieved]", "海神が浮上した！A-6が浜に上がってくる。上陸艇が着くまで、海神が浜を守るぞ！",
                       "The Wadatsumi are surfacing! The A-6s are coming up onto the strand, and they'll hold it until the landing craft get in!",
                       "わだつみが浮上した！エーシックスが浜に上がってくる。じょうりく艇が着くまで、わだつみが浜を守るぞ！"),
    "st_hl_cp_a6_posts": ("CF", "[firm]", "A-6、浜に展開した。これで海岸は押さえた。",
                          "The A-6s have dug in on the strand. The beach is ours now.",
                          "エーシックス、浜にてんかいした。これで海岸は押さえた。"),
    "st_hl_01_ceiling": ("01", "[firm] [urgent]", "光線級が平原から海を見てる。上がったら終わりよ。波をかすめて飛びなさい。",
                         "The Laser-class out on the plain can see the water. Climb and you're dead. Skim the waves.",
                        "こうせんきゅうが平原から海を見てる。上がったら終わりよ。波をかすめて飛びなさい。"),
    "st_hl_cp_beach": ("CF", "[urgent]", "浜と崖の上にBETAを確認。上陸艇の第一波は数分後に着く。",
        "BETA on the strand and up on the bluff. The first landing craft are a few minutes out.",
        "浜とがけの上にベータを確認。じょうりく艇の第一波は数分後に着く。"),
    "st_hl_01_clear": ("01", "[commanding] [urgent]", "崖の上を制圧する！浜にいる奴も、ボートが来る前に片付けて！",
                       "Clear the bluff top! Anything still on the beach, burn it off before the boats come in!",
                        "がけの上を制圧する！浜にいる奴も、ボートが来る前に片付けて！"),
    "st_hl_cp_cleared": ("CF", "[crisp]", "崖の上は制圧した。艦隊は砲撃を前方の平原へ移す。上陸部隊が上がってくるぞ。",
        "The bluff top's clear. The fleet's lifting its fire onto the plain ahead of you, and the landing force is coming in now.",
        "がけの上は制圧した。艦隊は砲撃を前方の平原へ移す。じょうりく部隊が上がってくるぞ。"),
    # (the restock at THE FOB, and a FOB that's gone: the canisters after all)
    "st_hl_cp_fob": ("CF", "[crisp] [urgent]", "タカ小隊、浜の前線基地で補給トラックが動いている。いったん戻って補給しろ。それから進撃だ。",
        "Taka Flight, the rig trucks are running at the FOB on the strand. Get back down there, rearm and refuel, and then we push.",
        "タカ小隊、はまのぜんせん基地でほきゅうトラックが動いている。いったん戻ってほきゅうしろ。それからしんげきだ。"),
    "st_hl_01_fob": ("01", "[commanding] [urgent]", "全機、前線基地へ戻って！順番に補給して、弾倉も燃料も満タンに。終わったらすぐ平原へ戻るわよ！",
        "Everyone back to the FOB! One at a time through the bays, full magazines and full tanks, then straight back up the plain!",
        "全機、ぜんせん基地へ戻って！順番にほきゅうして、だんそうも燃料も満タンに。終わったらすぐ平原へ戻るわよ！"),
    "st_hl_cp_fob_lost": ("CF", "[urgent] [grim]", "前線基地の補給トラックがやられた！代わりに艦隊が崖の上へキャニスターを撃ち込む。そっちで補給しろ！",
        "We've lost the FOB's rig trucks! The fleet's firing canisters onto the bluff instead, so restock from those!",
        "ぜんせん基地のほきゅうトラックがやられた！代わりにかんたいががけの上へキャニスターを撃ち込む。そっちでほきゅうしろ！"),
    # (the beach's two ends, the Developer 2026-11-05: "make sure lines are appropriate e.g. 'beach has been thinned out' at
    # 1000 kills or 'sending units in to secure beach' at 4 minutes": story.gd "say_exit")
    "st_hl_cp_thinned": ("CF", "[crisp] [relieved]", "浜の敵はかなり減った、よくやった！艦隊は砲撃を前方の平原へ移す。上陸部隊が上がってくるぞ。",
        "That's thinned the beach out, good work! The fleet's lifting its fire onto the plain ahead of you, and the landing force is coming in now.",
        "浜のてきはかなり減った、よくやった！艦隊は砲撃を前方の平原へ移す。じょうりく部隊が上がってくるぞ。"),
    "st_hl_cp_sending": ("CF", "[urgent] [tense]", "もう待てない、上陸部隊を今送り込む！浜はまだ片付いていない。ボートを援護して、一緒に浜を確保しろ！",
        "We can't wait any longer, we're sending the landing force in now! The beach isn't clear yet, so cover the boats and secure it with them!",
        "もう待てない、じょうりく部隊を今送り込む！浜はまだ片付いていない。ボートをえんごして、一緒に浜を確保しろ！"),
    # THE FLEET UNDER FIRE (scripts/fleet_damage.gd: each once a sortie; the Heavy Laser-class's by StrainWatch too)
    "st_hl_cp_fleet_apron": ("CF", "[crisp] [urgent]", "戦艦が砲撃をエプロンへ移す。光線級は砲弾を狙うはずだ。",
        "The battleships are shifting their fire onto the apron. The Laser-class will turn on the shells.",
        "戦艦が砲撃をエプロンへ移す。こうせんきゅうは砲弾を狙うはずだ。"),
    "st_hl_cp_fleet_lased": ("CF", "[urgent] [tense]", "艦隊がレーザー照射を受けている！沖の艦が焼かれている！各艦でダメコン中だ。お前たちは戦闘を続けろ！",
                             "Laser fire on the fleet! They're burning the ships offshore! Damage control's on it, so you keep fighting!",
                             "かんたいがレーザーしょうしゃを受けている！おきの艦が焼かれている！かくかんでダメコン中だ。お前たちは戦闘を続けろ！"),
    "st_hl_cp_fleet_crippled": ("CF", "[urgent] [shaken]", "艦が一隻やられた！艦首から艦尾まで燃えている…残りの艦隊はまだ撃ち続けている、止まるな！",
                                "We've lost a ship out there, she's burning from bow to stern... The rest of the fleet is still firing, so don't stop!",
                                "艦がいっせきやられた！かんしゅからかんびまで燃えている…残りのかんたいはまだ撃ち続けている、止まるな！"),
    "st_hl_cp_fleet_sunk": ("CF", "[shaken] [urgent]", "沈んでいく……くそ、沈んでいくぞ！全機、次の艦がやられる前に、あの重光線級を仕留めろ！",
                            "She's going down... God, she's going down! All flights, kill that Heavy Laser-class before it takes another one!",
                            "沈んでいく……くそ、沈んでいくぞ！全機、次の艦がやられる前に、あのじゅうこうせんきゅうを仕留めろ！"),
    "st_hl_cp_hl_fleet": ("CF", "[urgent] [commanding]", "西の高台に重光線級！艦隊を撃っている！タカ小隊、一番近いのはお前たちだ。射線の下にもぐって、戦艦がやられる前に潰せ！",
                          "Heavy Laser-class on the high ground to the west, and it's firing on the fleet! Taka Flight, you're the closest. Get in under its line and kill it before it takes the battleships!",
                          "西の高台にじゅうこうせんきゅう！かんたいを撃っている！タカ小隊、一番近いのはお前たちだ。しゃせんの下にもぐって、せんかんがやられる前に潰せ！"),
    "st_hl_01_posts": ("01", "[commanding] [urgent]", "防衛線に沿って散開！西、中央、東に分かれて！奴らはハイヴから平原をまっすぐ下りてくるわ。上陸艇には一匹も近づけないで！",
                       "Spread out along the line! West, centre, east! They'll come straight down the plain from the Hive. Nothing gets through to the boats!",
                        "防衛線に沿って散開！西、中央、東に分かれて！奴らはハイヴから平原をまっすぐ下りてくるわ。じょうりく艇には一匹も近づけないで！"),
    "st_hl_cp_wave1": ("CF", "[crisp]", "第一波、着岸。戦車小隊と装甲車が崖を上がる。",
                       "First wave's on the beach. A tank platoon and the IFVs are coming up the bluff.",
                        "第一波、着岸。戦車小隊と装甲車ががけを上がる。"),
    "st_hl_cp_craft_hit": ("CF", "[urgent] [grim]", "上陸艇が一隻やられた！浜で戦車が燃えている。第一波の戦力は半減した。",
                           "We've lost a landing craft! Tanks burning on the strand. The first wave's down by half.",
                        "じょうりく艇が一隻やられた！浜で戦車が燃えている。第一波の戦力は半減した。"),
    "st_hl_02_craft": ("02", "[shaken]", "あの人たち…上陸する前に…",
                       "Those crews... they didn't even make it off the boat...",
                        "あの人たち…じょうりくする前に…"),
    "st_hl_cp_wave2": ("CF", "[crisp]", "第二波、着岸。機甲部隊、崖の上へ。",
                       "Second wave's ashore. More armour coming up onto the bluff.",
                        "第二波、着岸。きこう部隊、がけの上へ。"),
    "st_hl_cp_wave3": ("CF", "[crisp]", "第三波、着岸。砲兵と補給車両が揚がる。もう少しだ。",
                       "Third wave. The guns and the supply trucks are coming ashore. Nearly there.",
                        "第三波、着岸。砲兵と補給車両があがる。もう少しだ。"),
    "st_hl_cp_guns": ("CF", "[crisp] [pleased]", "第三波が着岸した。ロケット砲と自走砲も揚がった。前進するときは、あれが援護する。",
                      "Third wave, and they've brought rockets and self-propelled guns. They'll cover you when you push.",
                        "第三波が着岸した。ロケット砲とじそうほうもあがった。前進するときは、あれが援護する。"),
    "st_hl_cp_contact": ("CF", "[urgent] [shouting]", "ハイヴ方向に動きあり。大きな群れが平原を下って橋頭堡に向かっている。",
                         "Movement from the Hive. A big group's coming down the plain, heading for the beachhead.",
                        "ハイヴ方向に動きあり。大きな群れが平原を下ってきょうとうほに向かっている。"),
    "st_hl_03_more": ("03", "[strained] [shouting]", "まだ来る…地面から次々に湧いてきやがる！",
                      "There's more of them. They just keep pouring out of the ground!"),
    "st_hl_cp_dd": ("CF", "[urgent] [shouting]", "突撃級の横隊！砂煙の中から橋頭堡に突っ込んでくる！上陸艇が狙われるぞ！",
                    "A line of Destroyer-class coming out of the dust, straight at the beachhead! They're going for the landing craft!",
                        "突撃級のおうたい！砂煙の中からきょうとうほに突っ込んでくる！じょうりく艇が狙われるぞ！"),
    "st_hl_01_dd": ("01", "[commanding] [shouting]", "正面から受けるな！横に回って、脚と背中を撃ちなさい！ボートに届かせないで！",
                    "Don't take them head-on! Get round their flanks and hit them in the legs and the back! Don't let them reach the boats!"),
    "st_hl_cp_hold30": ("CF", "[urgent]", "あと三十秒。最後の車両が崖を上がっている。",
                        "Thirty seconds. The last of the vehicles are coming up the bluff.",
                        "あと三十秒。最後の車両ががけを上がっている。"),
    "st_hl_cp_ashore": ("CF", "[tired] [relieved]", "揚陸完了。機甲部隊が陣地を固めた。防衛線は陸軍が引き継ぐ。",
                        "That's everything ashore. The armour's dug in, and the army has the line now.",
                        "ようりく完了。きこう部隊が陣地を固めた。防衛線は陸軍が引き継ぐ。"),
    "st_hl_01_ashore": ("01", "[breathing hard] [relieved]", "…いい仕事だったわ、みんな。でも、まだ終わりじゃない。",
                        "...Good work, everyone. But we're not done yet."),
    "st_hl_cp_supply": ("CF", "[crisp]", "艦隊が補給コンテナを撃ち込む。崖の上、線の後ろだ。光線級に気をつけろ、何発かは焼かれるぞ。",
                        "The fleet's firing supply canisters in, onto the bluff top behind the line. Watch the Laser-class, they'll burn some of them on the way in.",
                        "艦隊が補給コンテナを撃ち込む。がけの上、線の後ろだ。こうせんきゅうに気をつけろ、何発かは焼かれるぞ。"),
    "st_hl_01_supply": ("01", "[calm]", "一人ずつ補給して。弾倉と推進剤、満タンにしておきなさい。この先は長いわよ。",
                        "Take turns at the canisters. Full magazines, full tanks. It's a long way in from here."),
    "st_hl_01_push": ("01", "[determined]", "全機、補給は済んだわね。次は奥へ進む。門まで一気に行くわよ。",
                      "Everyone restocked? Good. Now we go in. All the way to the gate.",
                        "全機、補給は済んだわね。次は奥へ進む。もんまで一気に行くわよ。"),
    "st_hl_03_push": ("03", "[grim humour]", "門ねえ…あの化け物の玄関口か。",
                      "The gate, huh... the front door to that thing.",
                        "もんねえ…あの化け物の玄関口か。"),
    "st_hl_cp_push": ("CF", "[crisp] [urgent]", "陸軍が後ろから上がってくる。エプロンの光線級はまだ生きている。天井は低いままだ。",
        "The army's moving up behind you. The Laser-class on the apron are still up, so the ceiling's still right on the floor.",
        "陸軍が後ろから上がってくる。エプロンのこうせんきゅうはまだ生きている。天井は低いままだ。"),
    "st_hl_01_lasers": ("01", "[focused]", "地形を使って。低く、回り込んで、撃つ時だけ顔を出すの。チャフも惜しまないで。",
                        "Use the ground. Stay low, come round them, and only show yourself when you're shooting. Don't be stingy with the chaff."),
    "st_hl_cp_lz": ("CF", "[urgent]", "西の平原に、もう一群の光線級を確認！左を警戒しろ！",
                    "A second Laser-class group out west on the apron! Watch your left!",
                        "西の平原に、もう一群のこうせんきゅうを確認！左を警戒しろ！"),
    "st_hl_cp_flank": ("CF", "[urgent] [shouting]", "西に戦車級の大群！陸軍の線の脇に回り込んでいる！",
                       "A big mass of Tank-class out west! They're working round the side of the army's line!",
                        "西にせんしゃきゅうの大群！陸軍の線の脇に回り込んでいる！"),
    "st_hl_02_flank": ("02", "[urgent]", "隊長、陸軍がやられます！戻りますか！？",
                       "Lead, the army's going to get hit! Do we go back for them?!"),
    "st_hl_cp_ceiling": ("CF", "[relieved]", "光線級の全滅を確認した。これで高度を取れる。今のうちだ。",
                         "Laser-class confirmed down. The ceiling's up. Use it while you've got it.",
                        "こうせんきゅうの全滅を確認した。これで高度を取れる。今のうちだ。"),
    "st_hl_02_ceiling": ("02", "[breathless] [excited]", "空が…こんなに広かったんだ…！",
                         "The sky... I'd forgotten how big it is!"),
    "st_hl_01_jump": ("01", "[exhilarated] [commanding]", "全機、跳ぶわよ！門まで一気に！",
                      "All units, jump! Straight to the gate, all in one go!",
                        "全機、とぶわよ！もんまで一気に！"),
    "st_hl_01_gate": ("01", "[commanding] [urgent]", "門の周りを片付ける！工兵が来るまで、ここを空けておくのよ！",
                      "Clear round the gate! Keep it open until the engineers get here!",
                        "もんの周りを片付ける！こうへいが来るまで、ここを空けておくのよ！"),
    "st_hl_cp_gate_front": ("CF", "[urgent]", "門の周りに要撃級が固まっている。正面は守りが厚いぞ。",
                            "Grappler-class packed round the gate. It's thick from the front.",
                        "もんの周りにようげききゅうが固まっている。正面は守りが厚いぞ。"),
    "st_hl_cp_eng_coming": ("CF", "[urgent]", "工兵はまだ戦車の後ろを移動中だ。到着するまで門を空けておけ！",
        "The engineers are still coming up behind the armour. Keep that gate open until they get there!",
        "こうへいはまだ戦車の後ろを移動中だ。とうちゃくするまでもんを空けておけ！"),
    "st_hl_cp_eng_lost": ("CF", "[urgent] [grim]", "工兵がやられた！第二班を前線から上げる。門を空けておけ！",
        "We've lost the engineer team! Another team is moving up from the line, so keep that gate open until they arrive!",
        "こうへいがやられた！第二班を前線から上げる。もんを空けておけ！"),
    "st_hl_cp_eng_second": ("CF", "[urgent]", "第二班が門に着いた！最初からやり直しだ、持ちこたえろ！",
        "The second team has reached the gate! They have to start the whole job again, so hold on!",
        "第二班がもんに着いた！最初からやり直しだ、持ちこたえろ！"),
    "st_hl_cp_eng_none": ("CF", "[urgent] [grim]", "工兵は全滅だ！陸軍の工兵が徒歩で向かう。門を守り抜け！",
        "We've lost the last engineer team! Army sappers are going in on foot, so hold that gate until they get there!",
        "こうへいは全滅だ！陸軍のこうへいが徒歩で向かう。もんを守り抜け！"),
    "st_hl_cp_engineers": ("CF", "[crisp] [urgent]", "工兵が門に到着した。二分もらえれば突入路を標示できる。",
        "The engineers have reached the gate. Give them two minutes, and they'll mark a way inside!",
        "こうへいがもんにとうちゃくした。二分もらえればとつにゅうろをひょうじできる。"),
    "st_hl_01_engineers": ("01", "[firm]", "工兵には指一本触れさせない。全機、門の周りに！",
                           "Nobody touches those engineers. All units, round the gate!",
                        "こうへいには指一本触れさせない。全機、もんの周りに！"),
    "st_hl_cp_gate_contact": ("CF", "[urgent]", "ハイヴから増援！門に向かってくる！",
                              "More of them out of the Hive, heading for the gate!",
                        "ハイヴから増援！もんに向かってくる！"),
    "st_hl_cp_counter": ("CF", "[urgent] [shouting]", "反撃だ！ハイヴが全力で押し返してくる！",
                         "Counterattack! The Hive's throwing everything it has at you!"),
    "st_hl_03_counter": ("03", "[shouting]", "冗談じゃねえ…これ全部、あの穴から出てきたのかよ！",
                         "You've got to be kidding me... all of that came out of that one hole?!"),
    "st_hl_cp_gate30": ("CF", "[urgent]", "工兵、あと三十秒！",
                        "Thirty seconds and the engineers are done!",
                        "こうへい、あと三十秒！"),
    "st_hl_cp_done": ("CF", "[relieved] [proud]", "突入路、確保。門は陸軍が押さえた。タカ小隊、よくやった。第二段階はここから始まる。",
                      "The way in is marked and the army has the gate. Well done, Taka Flight. Phase two starts from here.",
                        "とつにゅうろ、確保。もんは陸軍が押さえた。タカ小隊、よくやった。第二段階はここから始まる。"),
    "st_hl_01_done": ("01", "[tired] [quiet]", "……ハイヴの入り口に、今、人間が立ってる。それだけで今日は十分よ。",
                      "...People are standing at the mouth of a Hive. For today, that's enough."),
    "st_hl_02_done": ("02", "[quiet] [uneasy]", "…いつか、あの中に入るんですよね。",
                      "...And someday someone's going to have to go down there, aren't they."),
    # THE DRIFT AMBUSH (scripts/drift_ambush.gd): SHIDEN Flight (SH1-SH3: data/radio_lines.json speakers), calm going in,
    # then torn apart; the flight going in after them. JA: GPT's speech pass 2026-11-13.
    "st_hl_sh1_going_in": ("SH1", "[calm] [professional]", "CP、こちら紫電1。坑道入口に到達。紫電小隊、降下経路の偵察に入る。",
        "CP, Shiden-1. We're at the drift mouth. Shiden Flight going in to scout the way down.",
        "シーピー、こちらしでんいち。こうどう入口にとうたつ。しでん小隊、こうかけいろのていさつに入る。"),
    "st_hl_sh1_lamps": ("SH1", "[calm] [low]", "ライト点灯。縦列を詰めろ。天井に注意。",
        "Lamps on. Tight column. Watch the roof.", "ライトてんとう。じゅうれつを詰めろ。てんじょうに注意。"),
    "st_hl_sh2_chamber": ("SH2", "[quiet] [focused]", "大空洞だ……支柱だらけ。動きなし。",
        "Big chamber... pillars everywhere. No movement.", "だいくうどうだ……しちゅうだらけ。うごきなし。"),
    "st_hl_sh3_moved": ("SH3", "[uneasy] [whispering]", "待て……何か動いた。天井か……？",
        "Wait... something moved. Up on the roof?", "待て……何か動いた。てんじょうか……？"),
    "st_hl_sh1_four": ("SH1", "[alarmed] [shouting]", "紫電4？　紫電4、応答しろ！　……4番機が消えた！",
        "Shiden-4? Shiden-4, respond! ...Four's gone!", "しでんよん？　しでんよん、おうとうしろ！　……よんばんきが消えた！"),
    "st_hl_sh2_where": ("SH2", "[panicked] [screaming]", "どこだ！？　どこにいる！？　見えない！",
        "Where is it?! Where is it?! I can't see it!"),
    "st_hl_sh3_tank": ("SH3", "[shouting over gunfire] [panicked] [fast] [out of breath] [screaming]", "なんだあれっ！？　せ、戦車級――！？　でかすぎ――！",
        "What the hell is that?! Is that a Tank-class?! It's huge—", "なんだあれっ！？　せ、せんしゃきゅう――！？　でかすぎ――！"),
    "st_hl_sh2_lost": ("SH2", "[gasping] [panicked] [sobbing]", "くそっ……見失った……速すぎる……嫌、嫌、来ないで――！ [screaming] [choking]",
        "Shit... I lost it... it's so fast... no, no, no—"),
    "st_hl_sh1_cp": ("SH1", "[shouting over gunfire] [panicked] [fast] [out of breath] [screaming]", "CP！　CP！　紫電1！　全滅だ！　来る、来るっ――うわあああっ――",
        "CP! CP! Shiden-1! We're being wiped out! It's coming, it's coming—", "シーピー！　シーピー！　しでんいち！　ぜんめつだ！　来る、来るっ――うわあああっ――"),
    "st_hl_cp_shiden": ("CF", "[urgent] [tense]", "紫電小隊、状況を報告！　紫電小隊！　……紫電1、応答しろ！",
        "Shiden Flight, report! Shiden Flight! ...Shiden-1, respond!", "しでん小隊、状況を報告！　しでん小隊！　……しでんいち、おうとうしろ！"),
    "st_hl_cp_taka_in": ("CF", "[grim] [firm]", "タカ小隊、紫電小隊が坑道内で通信途絶。進入して状況を確認しろ。ライト点灯。",
        "Taka Flight, Shiden's gone silent in the drift. Get in there and find out what happened. Lamps on.",
        "タカ小隊、しでん小隊がこうどう内でつうしんとぜつ。しんにゅうして状況を確認しろ。ライトてんとう。"),
    "st_hl_01_taka_in": ("01", "[firm] [tense]", "了解。タカ小隊、私に続け。坑道へ入る。",
        "Copy. Taka Flight, with me. Into the drift.", "了解。タカ小隊、私に続け。こうどうへ入る。"),
    "st_hl_03_what": ("03", "[shaken] [quiet]", "なんだよ、これ……何にやられたんだ？", "What the hell... what did this?"),
    "st_hl_02_bodies": ("02", "[quiet] [uneasy]", "死骸がない……BETAの。ひとつも。",
        "There's no bodies... of them, I mean. Not a single BETA.", "しがいがない……ベータの。ひとつも。"),
    "st_hl_01_tight": ("01", "[low] [firm]", "隊形を崩すな。ライトを全周に向けろ。",
        "Stay tight. Lamps on everything.", "たいけいを崩すな。ライトをぜんしゅうに向けろ。"),
    "st_hl_03_hear": ("03", "[whispering] [scared]", "今……何か聞こえなかった？", "Did you hear something...?"),
    "st_hl_02_not_soldier": ("02", "[whispering] [tense]", "……兵士級じゃない。", "...That's no Soldier-class.", "……へいしきゅうじゃない。"),
    "st_hl_02_on_four": ("02", "[shouting] [panicked]", "4番機に取りついた！　タカ4に取りついた！",
        "It's on Four! It's on Four!", "よんばんきに取りついた！　タカよんに取りついた！"),
    "st_hl_01_dead": ("01", "[gasping] [shaken]", "……死んだの？　……CP、こちらタカ1。紫電小隊は全滅。全四機。ここにいた何かにやられた……あんなBETA、見たことがない。",
        "...Is it dead? ...CP, Taka-1. Shiden Flight is gone. All four. Whatever was in here killed them... and it's nothing we've seen before.",
        "……死んだの？　……シーピー、こちらタカいち。しでん小隊はぜんめつ。ぜんよんき。ここにいた何かにやられた……あんなベータ、見たことがない。"),
    "st_hl_01_gone_deeper": ("01", "[gasping]", "奥へ逃げた……追うな！　誰も追うな！", "It's gone... deeper in. Nobody follow it!"),
    "st_hl_cp_pull_back": ("CF", "[grim]", "……了解、タカ1。門まで後退しろ。", "...Understood, Taka-1. Pull back to the gate.",
        "……了解、タカいち。もんまで後退しろ。"),
    "st_hl_01_rtb": ("01", "[tired] [quiet]", "全機、艦に戻るわよ。足場はできた。…それだけの価値があればいいけど。",
                     "All units, back to the ship. We've given them a foothold. Let's hope it turns out to be worth it."),
    "st_hl_02_rtb": ("02", "[quiet]", "空母が見えた…帰れるんですね。",
                     "I can see the carrier... we're actually going home."),
    "st_hl_cp_abort": ("CF", "[stern] [grim]", "タカ小隊、撤退を許可する。海へ出ろ。母艦へ戻れ。",
                       "Taka Flight, you're cleared to withdraw. Get out over the water and back to the carrier."),
}
BRIEF = {
    "hl_b_open": ("[cold] [measured]", "タカ小隊。これがハイヴだ。何年もかけて、この海岸を丸裸にしてきた。今日の作戦は、あれを落とすための第一段階だ。",
                  "Taka Flight. This is the Hive. It's spent years stripping this whole coast bare. Today's operation is the first stage of taking it."),
    "hl_b_launch": ("[measured]", "空母から発艦する。艦隊は沖合だ。戦艦が浜の上の崖を砲撃する。その下を、海面すれすれで突入しろ。",
                    "You launch from the carrier. The fleet will be standing off the coast, and the battleships will be shelling the bluff above the beach while you go in under their shells, right down on the water.",
                        "空母から発艦する。艦隊は沖合だ。戦艦が浜の上のがけを砲撃する。その下を、海面すれすれで突入しろ。"),
    "hl_b_lasers": ("[cold] [warning]", "平原の縁に光線級がいる。あの位置からは海まで見えている。上がれば撃ち落とされる。低く飛べ。",
                    "There are Laser-class on the edge of the plain, and from there they can see right out over the water. Climb and they'll take you down. Stay low.",
                        "平原のへりにこうせんきゅうがいる。あの位置からは海まで見えている。上がれば撃ち落とされる。低く飛べ。"),
    "hl_b_beach": ("[measured] [firm]", "崖の上のBETAを一掃しろ。それから、上陸部隊が揚がるまで橋頭堡の線を守れ。戦車、装甲車、砲兵。全部が揚がるまでだ。",
                   "Clear the BETA off the bluff top. Then hold the beachhead's line while the landing force comes ashore: the tanks, the IFVs and the guns. Every one of them.",
                        "がけの上のベータを一掃しろ。それから、じょうりく部隊があがるまできょうとうほの線を守れ。戦車、装甲車、砲兵。全部があがるまでだ。"),
    "hl_b_supply": ("[measured]", "陸に足場ができたら、艦隊が補給コンテナを撃ち込む。弾と推進剤を補充しろ。その先が本番だ。",
                    "Once there's a foothold, the fleet will fire supply canisters onto it. Rearm and refuel there, because what comes after is the hard part."),
    "hl_b_gate": ("[grim] [firm]", "平原の光線級を潰し、陸軍と共にハイヴの門まで押し上げろ。地下への入り口だ。工兵が突入路を標すまで守れ。そこが第二段階の出発点になる。",
                  "Then push inland with the army behind you, kill the Laser-class on the plain, and take the gate: a way down into the Hive. Hold it while the engineers mark the way in. That's where phase two will start from.",
                        "平原のこうせんきゅうをつぶし、陸軍と共にハイヴのもんまで押し上げろ。地下への入り口だ。こうへいがとつにゅうろをしるすまで守れ。そこが第二段階の出発点になる。"),
    "hl_b_close": ("[firm] [quiet]", "人類はまだ、ハイヴを一つも取り返していない。これが最初の一歩だ。無駄にするな。",
                   "Nobody has ever taken a Hive back. This is the first step. Make it count."),
}


def write(path, d):
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(d, f, ensure_ascii=False, indent=1)
        f.write("\n")


os.makedirs(OUT, exist_ok=True)
for fn in os.listdir(OUT):
    if fn.endswith(".json"):
        os.remove(os.path.join(OUT, fn))  # (the packs are all written below: no stale variant left behind)
write(os.path.join(OUT, "sortie.json"), sortie)
write(os.path.join(OUT, "start_carrier.json"), start_carrier)
for v in ("armour", "guns", "damaged"):
    write(os.path.join(OUT, "beach_%s.json" % v), beach_pack(v))
write(os.path.join(OUT, "supply_drop.json"), supply_drop)
for v in ("front", "flank", "counter"):
    write(os.path.join(OUT, "push_%s.json" % v), push_pack(v))
write(os.path.join(OUT, "rtb_fleet.json"), rtb_fleet)
# THE BACKUP FLIGHT (scripts/relief_flight.gd; MISSION_RULES 4.2): LASERJAGD (NEW)'s relief, off the carrier into the beachhead's
# hold and from the beachhead up to the drift mouth; nothing at S in the gate hold half the time (S is brutal)
rel = json.load(open(os.path.join(ROOT, "data", "sorties", "laserjagd_v2", "relief.json"), encoding="utf-8"))
rel["_doc"] = "OPERATION: BEACHHEAD's backup flight (tools/sortie/gen_hive_landing.py; base: LASERJAGD (NEW)'s relief.json): launched off the carrier into the holds."
rel["profiles"] = {
    "beach_hold": {"eta": {"C": [55, 70], "B": [60, 75], "A": [70, 90], "S": [100, 120]}, "delay": {}, "none": {"S": 0.4},
                   "short": {"A": 0.3, "S": 0.5}, "on_line": "st_sj_cp_relief_join", "spawn_back": 3000.0},
    "gate_hold": {"eta": {"C": [50, 65], "B": [55, 70], "A": [65, 85], "S": [80, 100]}, "delay": {}, "none": {"S": 0.5},
                  "short": {"A": 0.3, "S": 0.5}, "on_line": "st_sj_cp_relief_join", "spawn_back": 2500.0}}
write(os.path.join(OUT, "relief.json"), rel)
# THE SECOND ELEMENT (the Developer 2026-11-04: "player should be a full flight of 8, split into 2 x 4, fighting somewhat close
# by but they can have their own objectives still"): THE OTHER FLIGHT (scripts/other_wing.gd) IN FORMATION, always, called TAKA
# 5-8 (one flight of 8); on the starboard pads beside you (CarrierStart); its station 1.1 km west of the flight's lead over the
# beach and the line (the west strand and the bluff's west end its ground), and at the Laser-class push its own group: THE
# SPLIT takes the west group (lz, always there now) while Taka 1-4 take the apron's
ow_base = json.load(open(os.path.join(ROOT, "data", "sorties", "laserjagd_anime", "other_wing.json"), encoding="utf-8"))
other_wing = {k: v for k, v in ow_base.items() if k not in ("formation",)}
other_wing["_doc"] = ("OPERATION: BEACHHEAD's second element, TAKA 5-8 (written by tools/sortie/gen_hive_landing.py): in formation, its "
                      "station 1.1 km west of the flight's lead; at the Laser-class push it splits off for the west group (lz).")
other_wing["chance"] = {"C": 1.0, "B": 1.0, "A": 1.0, "S": 1.0}
other_wing["formation"] = {"callsign": "flight", "number_from": 5, "station": [-1100.0, 0.0, 0.0], "station_kill": [-1100.0, 0.0, 0.0],
                           "split": {"_doc": "THE SPLIT: the Laser-class group furthest from the flight's lead (the west group) when "
                                             "the flight's kill starts, ground on its own, then back abreast.", "hold_r": 1500.0, "post": 450.0}}
write(os.path.join(OUT, "other_wing.json"), other_wing)
write(os.path.join(ROOT, "data", "missions", "hive_landing.json"), template)
# (lines added to the file by hand, not in RADIO, are kept; a line's recorded fields - its picked "salt", "settings" - too)
_rl_path = os.path.join(ROOT, "data", "radio_lines_landing.json")
_rl_old = json.load(open(_rl_path, encoding="utf-8"))["lines"] if os.path.exists(_rl_path) else {}
_rl = {}
for k, v in RADIO.items():
    e = dict({"speaker": v[0], "tags": v[1], "ja": v[2], "en": v[3]}, **({"say": v[4]} if len(v) > 4 else {}))
    for kk, vv in _rl_old.get(k, {}).items():
        if kk not in ("speaker", "tags", "ja", "en", "say"):
            e[kk] = vv
    _rl[k] = e
for k, v in _rl_old.items():
    if k not in _rl:
        _rl[k] = v
write(_rl_path, {
    "_doc": "OPERATION: BEACHHEAD's radio (tools/sortie/gen_hive_landing.py writes this: edit there). Text only until recorded.",
    "lines": _rl})
bp = os.path.join(ROOT, "data", "briefing_lines.json")
bl = json.load(open(bp, encoding="utf-8"))
have = {l["id"]: i for i, l in enumerate(bl["lines"])}
for k, v in BRIEF.items():
    e = {"id": k, "speaker": "HQ", "tags": v[0], "ja": v[1], "en": v[2]}
    if len(v) > 3:
        e["say"] = v[3]  # (the reading the voice is given: kana for words the TTS misreads)
    if k in have:
        bl["lines"][have[k]] = e
    else:
        bl["lines"].append(e)
with open(bp, "w", encoding="utf-8", newline="\n") as f:
    f.write(json.dumps(bl, ensure_ascii=False, indent=2) + "\n")  # (the file's own format: indent 2, so only our lines change)
print("wrote", OUT, "data/missions/hive_landing.json, data/radio_lines_landing.json, briefing lines", list(BRIEF))
