#!/usr/bin/env python3
"""THE SEAWALL: writes the sortie type data/sorties/seawall/*.json and its template data/missions/seawall.json.
Design: docs/missions/seawall_design.md (read docs/MISSION_RULES.md first).

  python tools/sortie/gen_seawall.py

Built on REFUGEE EXTRACTION ("base": "refugee": its evacuation, story, briefing and lines) the way REFUGEE (NEW) is:
stages in a fixed order, ONE route authority (the lead mode "plan") and ONE wave director (scripts/wave_director.gd).
The zone "seawall" only (the map: tools/zone_builder.gd, data/zones/seawall.json; the wall: scripts/seawall_site.gd).

The Developer 2026-11-03: "the ultimate goal is to hold as long as possible and buy time for the retreat of the
civilians. Make it fun, with lots of atmosphere and dread"; the end is always a defeat.

THE BEATS (the Developer 2026-11-04: "launching from the mountain hangar out the launch tubes, the first waves of beta
attack (destroyers), the gradual ramping of difficulty. Other flights being involved, a divert flight to go resupply at
frames and have a short breather, then the final surge with fort class, laser class, maybe heavy laser class etc, the
wall getting breached and whatever happens after that"; "give us a landing on the mountain base top bit where the elevator
is, re-arm and refuel at the frames there, go back out, do the breach where beta pour into the city and start killing and
eating and levelling it (if destroyers)"):
  THE LAUNCH (the tubes) -> THE WALL: LANDFALL (the Destroyer-class ram) and THE SIEGE (the waves build; one Fort-class
  mid-way when two or more are rolled) -> THE DIVERT (SHIDEN holds the wall, TAKA lands on the lift pad and goes through
  the frames: "frame_all"; a lull) -> BACK OUT -> THE SURGE (the waves at their worst, the rest of the Fort-class, the
  first carrying the Laser-class, the Heavy Laser-class let loose; 8 min) -> the wall still up: THE WALL HELD, and home;
  the wall broken through by the BETA (never by force):
  THE BREACH (the BETA pour through the hole into Shiomi: SeawallSite.pour; the Destroyer-class level it: EvacPressure's
  raze; the rest kill and feed on the crowds) -> THE WITHDRAWAL (a last minute for the convoys, then south) -> RTB.
The convoys run down the expressway the whole time (Evac's road evacuation): the score is who got out.
Any breach before THE SURGE jumps straight to THE BREACH ("breach_to").
"""
import json
import math
import os
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "data", "sorties", "seawall")
BASE = os.path.join(ROOT, "data", "sorties", "refugee", "sortie.json")
ZONE = os.path.join(ROOT, "data", "zones", "seawall.json")
GRADES = ["C", "B", "A", "S"]
FRONT = "@front"  # THE WALL: the post where the wave pressing hardest meets it (Story._wave_front)
TOWN_C = [0, -7420]
# THE RING ON THE WALL: the wall's arc is (near enough) a circle about [0, -55] of 8745 m (its middle and ends: a 2200 m sag
# over 5800 m either side); its sea face 30 m further out. A wave aims at a random point on that face across the bay.
RING_C = [0, -55]
RING_R = 8790.0
RING_ARC = [246.0, 294.0]  # degrees, 0 east, 90 south: the bay, short of the wall's ends
MUSIC_HOLD = ["res://audio/lounge_music/NDIV-Battle3.mp3", 0.0, 0.0, 171.4, -2.0, 6.0]
MUSIC_CLIMAX = ["res://audio/music/siege_pulse.mp3", 0.0, 0.0, 0.0, 0.0, 0.5]  # (the Developer 2026-11-09: "actually just use siege pulse / ndiv farmlaststand2", "its perfect": once through, no loop)
MUSIC_CITY = ["res://audio/music/ndiv_city_is_breached.mp3", 0.0, 0.0, 152.7, 0.0, 0.5]  # (the Developer 2026-11-13: "play siege pulse when a breach opens up, and then Ndiv-cityisbreached": after siege pulse, looped whole; replaces le poids du silence there)
SIEGE_S = 198.4  # (Siege Pulse's length: the withdrawal is timed to its end)

base = json.load(open(BASE, encoding="utf-8"))
zone = json.load(open(ZONE, encoding="utf-8"))
wall_f = next(f for f in zone["features"] if f["type"] == "wall")


def _focus_f():
    """The share of the wall's length where it comes nearest the city (Shiomi's middle): THE FOCUS."""
    pts = [(float(q[0]), float(q[1])) for q in wall_f["pts"]]
    lens = [0.0]
    for i in range(1, len(pts)):
        lens.append(lens[-1] + math.dist(pts[i], pts[i - 1]))
    best, bf = 1e18, 0.5
    for i in range(1, len(pts)):
        a, b = pts[i - 1], pts[i]
        for k in range(21):
            t = k / 20.0
            q = (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)
            d = math.dist(q, TOWN_C)
            if d < best:
                best, bf = d, (lens[i - 1] + (lens[i] - lens[i - 1]) * t) / lens[-1]
    return round(bf, 4)


FOCUS_F = _focus_f()


def plan(to, speed=130.0, agl=14.0, end="post", via=None):
    d = {"mode": "plan", "to": to, "speed": speed, "agl": agl, "end": end}
    if via:
        d["via"] = via
    return d


mission = json.loads(json.dumps(base["mission"]))
mission["zone"] = "seawall"
# STAGE C, THE ESCALATIONS (design 4; the Developer 2026-11-03: "Laser class then appear deployed by the fort, lowering
# the ceiling"): the Laser-class group asleep far out at sea, only when rolled (the formation's "roll": "lz"); the
# Fort-class sets it down at its feet as it comes within 900 m of the wall (SeawallSite._lz_drop) and the ceiling falls
# as they settle (story "ceiling_fall": 100 m with them 4 km off, 30 m at 0.9 km); back up when they're dead.
mission["formations"] = [
    {"group": "lz", "roll": "lz", "at": [0, -15500], "rx": 90.0, "rz": 70.0, "count": 60, "lasers": 5, "laser_spread": 50.0,
     "asleep": True, "drift": 0.0, "mix": {"tank": 0.7, "warrior": 0.3}}]
# THE HEAVY LASER ON THE WALL (strains 'heavy': the east headland's flank, held till THE SURGE's "heavy_go"): a shot every 40 s at the wall's
# most hurt segments where the BETA press, or a battery (SeawallSite: HeavyLaser.ship_src); two burn a hole through.
mission["heavy_ship"] = {"cool": 40.0, "hits": 1}
# (2026-11-05 audit: the generic bingo recall abandoned Shiomi 30 s into THE DIVERT, on the way up to refuel: here the
# lift pad's frames are the answer: StorySortie._dry_drop)
mission["lift_rearm"] = True
mission["hl_spot_charge"] = True  # (the Heavy Laser-class marked when it first charges (THE SURGE), not from the tubes, and none of StrainWatch's generic calls: THE SEAWALL has its own)
# THE FLEET IN THE BAY (the Developer 2026-11-05: "a dynamic and exciting mission as per the first episode of the
# anime": the fleet off the coast shelling the landing beach, its shells burned out of the sky once the Laser-class come):
# two battleships broadside to the beach, escorts; ZoneFleet / Bombardment (OPERATION: BEACHHEAD's, shared): real shells
# on BEACH_PTS (live BETA near them), the Laser-class intercepting what they can. The cues: "fleet_fire" at the landfall,
# "fleet_aim" onto the Fort-class through THE SURGE. Its shells kept 400 m+ off the wall's face.
BEACH_PTS = [[-900, -9500], [0, -9620], [900, -9500], [-1900, -9760], [1900, -9760], [0, -9880]]
mission["fleet"] = {"battleships": [[-2600, -15800, 90, 11], [2800, -16100, 90, 12]],
                    "escorts": [[-5200, -14900, 80, 11], [5300, -15100, 100, 12], [0, -17300, 90, 13], [-1200, -18200, 95, 14]],
                    "bombard": {"ships": [0, 1], "at": BEACH_PTS, "gap": 9.0},
                    # (THE FLEET UNDER FIRE, the Developer 2026-11-08: the Heavy Laser-class drives the battleships off: FleetDamage, the wall's
                    # SeawallSite.hl_ships putting a battleship still afloat first; gutted she's silent, sunk she's gone: the beach's shells stop)
                    "damage": {"protect": [], "seed": 79}}
# STAGE D, THE LIFT PAD (the Developer 2026-11-03: "the player can reload at frames on the mountain elevator area but
# eventually they will run out of supplies"): the RELOADING FRAME (scripts/resupply.gd: a gantry a TSF walks into and
# stands in; clamped, rearmed, refuelled) up on the east mountain's top, four bays, its trucks' STOCK finite (the
# grade's "stock_k"): when it's gone, it's gone. Called as the flight reaches the wall; the AI wing goes too when it's low.
LIFT = [7840, -13125]  # (the summit over the launch tubes' back, the Developer 2026-11-06)
# THE TRUCKS AT THE WALL (the Developer's playtest 2026-11-08: "remove the refuel inside the mountain since it takes us out the
# fight, have trucks move to the wall"): rig trucks (a truck with a telescoping arm, a bay each) drive up the expressway as the
# flight lands on the wall and park on the wall road 135 m behind it, east of the middle stretch the BETA pour at (in_band +-700 m);
# whoever's low drops back off the walkway to them. Buildings in the way are cleared ("clear").
# (the Developer's playtest 2026-11-21: "frames need a better clearer spot": at [900, -8690] the bays stood on the wall road at the
# container yard's edge, cranes and stacks round them. Now out on the open park strip between the wall's land face and the road,
# east of the middle-east ramp's top (it runs ~400-950 m along), the trucks off the road onto it)
FRAME = [1250, -8795]
ROAD_Z = -8745
mission["resupply"] = {"convoy": {"frame": FRAME, "yaw": 0.0, "bays": 4, "rigs": True, "clear": 48.0,
                                  "route": [[50, -7350], [66, -7700], [94, -8300], [112, -8660], [FRAME[0] - 160, ROAD_Z], [FRAME[0] - 60, ROAD_Z]],
                                  "trucks": ["frame", "ammo", "fuel", "fuel"],  # (a second bowser: the Developer 2026-12-09 #6, "fuel trucks near the rearming frame")
                                  "park": [None, [FRAME[0] + 70, ROAD_Z], [FRAME[0] + 95, ROAD_Z], [FRAME[0] + 120, ROAD_Z]],  # (rigs: [1], [2], [3] the ammo and fuel trucks')
                                  "speed": 14.0, "stock_k": 1.0, "ai_reach": 16000.0, "other_wing": True, "ai_max_flight": 1,
                                  "allies": ["a10_0", "a10_1", "a10_2"]}}  # (THE THUNDERBOLTS reload there too, the Developer 2026-11-08)  # (THE ROTATION: both flights' AI drop back from anywhere on the wall)
# THE THUNDERBOLTS (the Developer 2026-11-08: "bring in 3 of my fancy new A10 big boy mechs, they can arrive maybe half way or when
# things are starting to look a bit desperate. But ultimately they wont be enough"): three A-10 TSAs come in as THE SURGE starts
# ("ally_spawn" "a10"), on their units up the expressway from the south of the city and onto the walkway, one at the middle and
# one each side of it; at the first hole they drop back off the wall to cover it (SeawallSite._a10_fall_back) till they're overrun.
def wall_z(x):
    pts = wall_f["pts"]
    for a, b in zip(pts, pts[1:]):
        if a[0] <= x <= b[0]:
            return a[1] + (b[1] - a[1]) * (x - a[0]) / (b[0] - a[0])
    return pts[0][1]


mission["allies_later"] = {"a10": [
    # (on the walkway's sea edge, the Developer 2026-11-08: "have the a10s stand on the edge of the wall so they can proper see and fire where
    # they want"; 2026-11-09 "right on the edge of the wall so he can see down properly": 26 m out from the line, the walkway 29.5 m either side)
    {"name": "a10_%d" % k, "type": "a10", "count": 1, "at": [x, round(wall_z(x) - 26)], "face": 0.0, "orders": "hold", "ammo_k": 2.2,
     "route": [[x * 0.6 + 60, -7250 - 120 * k], [x, -8450]]}
    for k, x in enumerate([-380, 0, 380])]}
mission["params"] = [p for p in mission.get("params", []) if p[0] not in ("PROPELLANT",)] + [
    ["RESUPPLY", "Rig trucks on the wall road behind the wall's east stretch: magazines, pintle rounds and propellant while the stock lasts. It won't last"]]
mission["steps"] = ["THE LAUNCH", "THE WALL", "THE SURGE", "THE BREACH", "THE WITHDRAWAL", "HOME"]
# THE ARMY behind the wall (the wall road): a tank and an IFV every ~1.2 km, facing the sea, to back the wall's own guns.
# MOVING UP (the Developer 2026-11-04: "army assets move up to hold position nearer the wall and direct things"): they
# start south of Shiomi strung out down the expressway and drive up it in column (Allies "route"), through the city to
# the wall road, then along it to their posts; the prefectural police at the expressway's junctions in the city and the
# army's jeeps at the muster square, directing the traffic (parked, holding).
def road_x(z):
    a1, p1, a2, p2, ph, x0 = zone["road"]
    return a1 * math.sin(z / p1) + a2 * math.sin(z / p2 + ph) + x0


# THE TANKS UP ON THE WALL (the Developer 2026-11-21: ramps "shallow enough for things to drive up", "fix the ramps"): each post's
# tank drives on up the nearest ramp (SeawallSite.ramp_route, Allies) to the walkway, 12 m to the sea side of its middle (the
# guns' turrets 20 m out), where it can see the beach; its IFV stays on the wall road. False: both on the wall road as before.
WALL_TANKS = True
mission["allies"] = []
for i, x in enumerate(range(-4800, 4801, 1200)):
    t = max(-1.0, min(1.0, x / 5800.0))
    z = -11000 + 2200 * (1 - t * t) ** 0.7 + 170
    for kind, nm, off, k in (("mbt", "wall_%d" % i, [-18.0, 0.0], 0), ("ifv", "wall_%d_ifv" % i, [18.0, 10.0], 1)):
        z0 = -5600.0 + 70.0 * (2 * i + k)  # (strung out down the expressway south of the city, the nearest posts first)
        z1 = -8560.0
        route = [[round(road_x(z0)), round(z0)], [round(road_x(-7000.0)), -7000], [round(road_x(z1)), round(z1)], [round(x * 0.5), round((z1 + z) * 0.5)]]
        post = [x, round(wall_z(x) - 12)] if kind == "mbt" and WALL_TANKS else [x, round(z)]
        mission["allies"].append({"name": nm, "type": kind, "count": 1, "at": post, "face": 0.0, "offset": off, "orders": "hold",
                                  "route": route})
for i, zj in enumerate([-8150.0, -7570.0, -6990.0, -6410.0]):
    mission["allies"].append({"name": "police_%d" % i, "type": "civ_qc_police", "count": 1,
                              "at": [round(road_x(zj) + (17.0 if i % 2 == 0 else -17.0)), round(zj + 9.0)], "face": 90.0 if i % 2 == 0 else 270.0, "orders": "hold"})
mission["allies"].append({"name": "muster_jeeps", "type": "jeep", "count": 2, "at": [1205, -6290], "face": 200.0, "formation": "line", "spacing": 14.0, "orders": "hold"})
mission["ally_aim"] = {"near": 500.0, "far": 2200.0, "spread_x": 3.5, "shell_scatter": 0.025}
# THE WALL'S LINE for THE LINE POSTS (the flight's firing positions along it, MISSION_RULES 2.2: on the walkway, the deck)
# and the flanks' fortifications (the zone's own "defences", kept: a mission's block replaces the zone's).
mission["defences"] = {
    "_doc": "THE SEAWALL: the wall's line (the flight's posts on the walkway; a few gun pits on it) and the headlands' bunkers and casemates (the zone's positions).",
    "seed": 73, "garrison": "half",
    "lines": [{"line": wall_f["pts"], "front": [0.0, -1.0], "hasty": True, "every": 400.0, "pits": ["hmg"]}],
    "positions": zone["defences"]["positions"],
    "aim": {"near": 300.0, "far": 1100.0, "far_hit": 0.45}}


# THE WAVES out of the sea (WaveDirector "tiers" / "ramp"): small at first, the Destroyer-class's landfall the set piece,
# Grapplers from the third, the heaviest late (MISSION_RULES 3.1: never over 5 Destroyer-class a wave).
# THE WALL STANDING (tiers 0-3; the Developer 2026-11-04: "keep the grappler spawns relatively minimal until there is a
# breach, that way there is noone hanging around uselessly, just tanks that can climb and destroyers headbutting"): the
# waves are Tank-class (they climb it) and the tier's Destroyer-class (they ram it), a few Grappler- and Warrior-class only:
# nothing that can't get at the wall piles up at its foot. THROUGH THE HOLE (tiers 4-5, THE BREACH's pace "city"): the
# Grapplers and Warriors come with them, into the streets.
def tiers(k, d):
    # (SPREAD OUT, the Developer 2026-11-06: "spread out incoming spawns like the hive mission rather than clumping them all for
    # easy killing, some destroyer waves can be concentrated": the wall-standing tiers BEACHHEAD's 420 + 60 i x 240 + 30 i;
    # through the hole 300 x 180, pouring at it; tier 6 THE DESTROYER PACK, dense on purpose: MISSION_RULES 3.6)
    # (THE ATTACKED STRETCH, the Developer's playtest 2026-11-06: "keep the attacked section of the wall relatively narrow compared to
    # what it is now": narrower along the wall, as deep as before: they still come in spread out, up the beach)
    # (and again, the same playtest: "restrict the bulk of the attacks to a 10 or 15 wall chunk segment that is closest to the city i.e. the
    # middle": focus_max +- 255 m of the middle + these +- 240 m: 10-12 segments of 100 m)
    rxz = [(240.0, 240.0), (240.0, 270.0), (240.0, 300.0), (240.0, 330.0), (280.0, 240.0), (280.0, 240.0), (150.0, 90.0)]  # (tiers 4, 5 200 x 180 till the Developer's playtest 2026-11-09: "this herd right here is probably too dense, fps dropped": the same numbers, looser)
    base_t = [
        # (no Grapplers till the hole, the Developer 2026-11-08: "can you really lessen the number of grapplers until theres a breach since
        # they dont do anything": Tank-class in their place, the ones that climb)
        # (and the Developer's playtest 2026-11-09: "there are no zero grapplers, do like 1 o r 2 for a pack this size")
        # (MORE GRAPPLERS, the Developer 2026-11-28: "Inrease grappler ratio in the waves a little bit and allow htem to bash the wall
        # ineffectually so its not quite as much tank class spam": 1 -> 5-10 a wave in tiers 0-3 (0.0095/0.0075/0.006/0.0045 ->
        # 0.04/0.035/0.03/0.025, the Tank-class down to match), the held post-breach tiers 0.12/0.13 -> 0.16/0.17: b15c0cd8f)
        (3, 140, {"tank": 0.9, "warrior": 0.06, "grappler": 0.04}),
        # (THE REWORK, the Developer 2026-11-21: "far too many beta on field now, rework the general behavior to the beta horde
        # we use in other missions", "performance is horrendous on seawall right now mostly due to insane beta numbers": the
        # pools cut from 8,460 built to ~5,300 (most of them asleep at sea till launched) and every pace held to HORDE's
        # "max_total" of BETA awake on the map, so the pressure is constant but never piles past what a PC can run: hold 950, surge 1,150, the city 800 (its buildings,
        # crowds and razing cost the most; ~1,450 there ran 24-29 fps), the last minute 750; GPT's review 2026-11-22 cut the city's from 1,000)
        (3, 200, {"tank": 0.905, "warrior": 0.06, "grappler": 0.035}),
        (3, 240, {"tank": 0.91, "warrior": 0.06, "grappler": 0.03}),
        (3, 320, {"tank": 0.915, "warrior": 0.06, "grappler": 0.025}),  # (back to 6 x 460 2026-11-08 after 4 x 380 for a while: the far-sim tiers and the corpse re-pin fix freed the room; the Developer: "dont decimate beta numbers below a safe FPS threshhold")
        (2, 260, {"tank": 0.62, "warrior": 0.22, "grappler": 0.16}),  # (small pools: the director recycles them, and they're asleep at sea till then)
        (3, 300, {"tank": 0.61, "warrior": 0.22, "grappler": 0.17}),
        (3, 110, {"tank": 0.94, "warrior": 0.06, "grappler": 0.0}),  # (tier 6: the concentrated Destroyer-class wave)
    ]
    # (THE LASER-CLASS IN THE WAVES, the Developer 2026-11-08: "I didnt hear or see any normal laser class": the drop off the first Fort-class
    # can be dead before anyone sees it, so every second formation of the surge's and the breach's tiers carries 2-3 in with it)
    # (tier 3, THE SURGE's and the hold's last waves: 3-5 in every one, the Developer 2027-01-01: "spawn in more laser class then heavy laser class")
    return [dict({"pool": n, "count": int(round(c * k)), "destroyers": 5 if i == 6 else (d[min(i, 3)] if i < 4 else d[i - 2]), "mix": mx,
                  "rx": rxz[i][0], "rz": rxz[i][1]}, **({"lasers_every": 1, "lasers": [3, 5]} if i == 3 else {"lasers_every": 2, "lasers": [2, 3]} if i in (4, 5) else {}))
            for i, (n, c, mx) in enumerate(base_t)]


TIER_K = {"C": (0.8, [1, 2, 3, 4]), "B": (1.0, [2, 3, 4, 5]), "A": (1.2, [2, 3, 5, 5]), "S": (1.35, [3, 4, 5, 5])}
# THE LANDFALL (the Developer 2026-11-03: "BETA start with destroyers emerging from the sea and ramming the wall"): a line
# of Destroyer-class out of the surf 25 s into the hold, straight at the wall.
STRAYS = {"every": [9.0, 15.0], "strays": [0.1, 0.9], "keep_off": 0.05, "max_alive": 1400}  # (14-24 s till the 2026-11-21 rework: HORDE's droves, the beach never empty)  # (700 for a while 2026-11-08, put back: as the tier above)
LANDFALL_D = {"C": 8, "B": 10, "A": 12, "S": 14}


def landfall(g):
    n = LANDFALL_D[g]
    return {"pace": "town", "after": 3.0, "toward": "ring", "line": "", "count": n, "destroyers": n,
            "rx": 260.0, "rz": 45.0, "gap": 240.0, "resolved_k": 0.3}


LZ = {"C": 0.5, "B": 0.75, "A": 0.9, "S": 1.0}  # (the Laser-class drop's chance)
WALLS = {"C": {"1": 100}, "B": {"1": 80, "2": 20}, "A": {"1": 60, "2": 40}, "S": {"1": 40, "2": 60}}
# The hold ends when this many segments are down (the wall is lost) or the town's empty: whichever comes first.
WALL_LOST = {"C": 8, "B": 7, "A": 6, "S": 5}


STOCK_K = {"C": 1.4, "B": 1.0, "A": 0.8, "S": 0.6}  # (the lift pad's stock)


# NO GRADES (the Developer 2026-11-04: "no difficulty grades. The mission is a sort of hopeless last stand, so tune around
# that. Slow but constant grinding down"): every grade the same, ONE tuning (GRIND): the A-grade waves, the S landfall, the
# Laser-class always dropped, the lift pad's stock short. The rolled grade still exists (the sortie system's), it changes
# nothing here. No lulls (REFUGEE's "they've stopped, get them aboard"): the pressure never lets up.
GRIND = "A"


def grade(g):
    gs = base["grades"]["B"]
    ev = json.loads(json.dumps(gs["evac"]))
    ev["events"] = {"n": [0, 0], "w": {}}
    ev["lull_every"] = 1.0e9  # (no lulls)
    ev["lull_first"] = 1.0e9
    ev["escort_ambush"] = 0.0
    ev["escort_stall"] = False
    # (the crowds run for the square, not walk: ordered out with the BETA at the wall, 1.5-2.3 km across the rescaled Shiomi;
    # at a walk none had reached it 8 min on, the convoys 6-16 never filled: 2026-11-05 audit)
    ev["walk_k"] = 1.6
    return {"allowed": True, "tier": gs["tier"], "desc": "THE SEAWALL: hold the wall while Shiomi empties down the expressway.",
            "weights": {"start": {"hangar": 1}, "town": {"large": 1}, "exit": {"fallback": 1}, "rtb": {"home": 1}},  # (the start: THE BOX HANGAR; the tubes, "farp", only when forced: --sortie-roll=start:farp, the debug scene seawall_tube_launch)
            "beta": {"count": gs["beta"]["count"], "speed": gs["beta"]["speed"], "assault": 1.0}, "evac": ev,
            "director": {"tiers": tiers(*TIER_K[GRIND]), "setpiece": landfall("S")}, "walls": WALLS[GRIND], "wall_lost": WALL_LOST[GRIND],
            "lz": 1.0, "resupply": {"convoy": {"stock_k": STOCK_K[GRIND]}}}


sortie = {
    "_doc": "THE SEAWALL (docs/missions/seawall_design.md): hold the wall over Shiomi while its people go south down the expressway; "
            "it falls only if the BETA break it. Built on REFUGEE EXTRACTION (\"base\": its evacuation, story and lines). Written by tools/sortie/gen_seawall.py: edit that and re-run it.",
    "id": "seawall",
    "base": "refugee",
    "stages": [
        {"id": "start", "name": "THE LAUNCH", "variants": ["hangar", "farp"]},
        {"id": "town", "name": "THE WALL", "variants": ["large"]},
        {"id": "exit", "name": "THE WITHDRAWAL", "variants": ["fallback"]},
        {"id": "rtb", "name": "RTB", "variants": ["home"]},
    ],
    "abort_stages": ["start", "town", "exit"],
    # (THE HUD, the Developer 2026-11-04: "Only hud markers are for rearming, and then where a wall is being attacked": no
    # flight plan drawn, no Fort-class / Heavy Laser-class marks; SeawallSite marks the wall where it's attacked)
    "story": {"plan_labels": {"@front": "THE WALL", "sw_city": "SHIOMI", "sw_breach": "THE BREACH"}, "flightplan": False, "strain_marks": False,
              "sortie_park": {"1": [-15.0, 0.0], "2": [-45.0, 0.0], "3": [15.0, 0.0], "4": [45.0, 0.0],
                              "5": [-15.0, 35.0], "6": [-45.0, 35.0], "7": [15.0, 35.0], "8": [45.0, 35.0]},  # (the launch tubes' four bores, 30 m apart)
              "ceiling_fall": {"group": "lz", "c": [0, -8800], "far": 4000.0, "near": 900.0, "top": 100.0, "low": 30.0}},
    "grades": dict({"order": GRADES, "default": "B"}, **{g: grade(g) for g in GRADES}),
    # THE ROLLED GRADE: hidden, as LASERJAGD's and REFUGEE EXTRACTION's (one shared table).
    "grade_roll": json.load(open(os.path.join(ROOT, "data", "sorties", "laserjagd_v2", "sortie.json"), encoding="utf-8"))["grade_roll"],
    "mission": mission,
    "director": {
        "_doc": "THE WAVE DIRECTOR: out of the sea at a random point on the bay (ring: the sea side only), straight at the wall.",
        "pool": 5, "count": 120, "destroyers": 0, "rx": 160.0, "rz": 100.0, "mix": {"tank": 0.94, "warrior": 0.06, "grappler": 0.0},
        "tiers": tiers(1.0, [2, 3, 4, 5]),
        "cap": 5, "speed": 16.0,
        "line": "role:town.wall", "hold": "role:town.wall", "dir": [0.0, -1.0], "park": [-3150, -14800], "park_gap": 450.0,  # (the pool waits far out at sea, its row across the middle of the bay: from x 0 at 600 m its east end was on the hangar's mountain)
        # (THE FOCUS, the Developer 2026-11-04: "target the point where it curves in the most i.e. closest to people, and then
        # spread out to nearer points from there ... one small wall segment being attacked gradually turns into a large length
        # of that wall segment under siege": the waves' points along the wall drawn within "focus_w" of FOCUS_F, the
        # width growing by "focus_grow" a wave to "focus_max")
        "ring": {"c": RING_C, "r": RING_R, "arc": RING_ARC, "rest": [0, -8650], "focus": FOCUS_F, "focus_w": 0.01, "focus_grow": 0.002, "focus_max": 0.022,
                 "line": wall_f["pts"], "sea": [0, -15000], "span": [0.12, 0.88], "off": 40.0, "sea_ok": True},  # (the wall itself: WaveDirector's line ring)
        # THE STRAYS (the same playtest: "further out can have dribs and drabs of odd beta here and there for ambience and a chaotic battle
        # effect"): the pace's "stream": a handful every so often, anywhere along the wall outside the attacked stretch
        "stream": {"pool": 10, "count": 16, "destroyers": 0, "mix": {"tank": 0.75, "warrior": 0.25}, "rx": 45.0, "rz": 45.0},
        "pace": {
            # THE SIEGE: small at first, building slowly (tier 2 only by its end)
            # (THE REWORK 2026-11-21, "constant pressure to defend the wall": the first waves 8 s in, close together, so the beach
            # fills at once as HORDE's line does; then one every ~25 s, held by "max_total" (was 30 s, then 58 s down to 38 s:
            # 7 min into the hold only ~160 BETA were within 3 km of the player, report #14)
            # ("active_cap", the Developer 2026-11-22 "Yes, try that": at most 200 BETA broken off and fighting at once (the game's 320),
            # the rest of each pack pressing behind in its mass till there's room; the last 100 places still kept for those
            # nearest a human (Swarm.HUMAN_RESERVE), so it's the wall's far fights that wait. The frame's cost is the fighters.)
            "town": {"first": 8.0, "every": 25.0, "waves": 40, "max_alive": 1300, "max_total": 700, "wave_room": 150, "toward": "ring", "active_cap": 200,
                     "arrive": [1150.0, 1350.0], "ramp": [0, 1, 0, 1, 6, 1, 2, 2, 6, 2, 2, 3, 6, 2, 3],
                     "every_ramp": [6.0, 8.0, 26.0, 26.0, 25.0, 24.0, 24.0, 23.0, 22.0],
                     "charge": 22.0, "charge_to": 150.0, "stream": STRAYS},
            # THE DIVERT's lull: thin waves SHIDEN and the wall's guns can hold
            "lull": {"first": 30.0, "every": 75.0, "waves": 4, "max_alive": 500, "max_total": 600, "toward": "ring",
                     "arrive": [1150.0, 1350.0], "ramp": [0], "charge": 22.0, "charge_to": 150.0, "stream": STRAYS},
            # THE SURGE: everything at once
            # (active_cap 200 here and in the breach's "city" / "last", as the hold: the whole-mission run 2026-12-05 had 230-400 fighting
            # there, 15-16.5 ms CPU frames, 22-38% of them over 16.7 ms; the packs as big, the rest pressing behind in their masses)
            "surge": {"active_cap": 200, "first": 6.0, "every": 30.0, "waves": 40, "max_alive": 1100, "max_total": 600, "wave_room": 150, "toward": "ring", "held_tiers": [4, 5],
                      "arrive": [1150.0, 1350.0], "ramp": [2, 3, 6, 3, 3, 6, 3, 3, 6, 3, 3, 6, 3, 6, 3, 6, 3, 6, 3, 6, 3, 6, 3, 6, 3],
                      "every_ramp": [30.0, 27.0, 25.0, 23.0, 22.0, 22.0, 22.0, 22.0, 22.0, 22.0, 22.0, 22.0, 16.0],  # (THE FINAL PUSH, from ~5 min in: every other wave the Destroyer-class pack, the gaps shorter; the BETA awake at once as before)
                      "charge": 24.0, "charge_to": 150.0, "stream": STRAYS},
            # THE BREACH: they keep coming up the beach while the first are in the streets
            # (a third of them at the holes, SeawallSite.POUR_FOCUS; the rest along a wide stretch of the standing wall: "focus_wide" of its length either way of the middle)
            "city": {"active_cap": 200, "first": 6.0, "every": 22.0, "waves": 14, "max_alive": 1100, "max_total": 420, "wave_room": 150, "toward": "ring", "focus_wide": 0.14,
                     "arrive": [1150.0, 1350.0], "ramp": [4, 5], "charge": 24.0, "charge_to": 150.0, "stream": dict(STRAYS, strays=[0.25, 0.75])},  # (the Developer's playtest 2026-11-09: "too much happening on teh wall edges")
            "last": {"active_cap": 200, "first": 5.0, "every": 22.0, "waves": 8, "max_alive": 1100, "max_total": 370, "wave_room": 150, "toward": "ring", "focus_wide": 0.14,
                     "arrive": [1150.0, 1350.0], "ramp": [5], "charge": 24.0, "charge_to": 150.0},
        },
    },
}

# THE LAUNCH TUBES (v2, the Developer 2026-11-05: "build them into the side of the mountain facing the sea, nice long run
# (do it the same side as the elevator)"): the flight at the back of the east mountain's four 750 m bores (the zone's
# "gallery": data/zones/seawall.json), the catapult runs each down its rail and out of the portal over the bay; TUBES_OUT
# straight out of the portal (the flight's heading in the bores, and the lead's first leg).
TUBES_OUT = [6034, -13125]  # (out of the sea cliff, west over the water: the Developer 2026-11-06)
TUBE_PA3_T = 23.0  # (the count: audio/sfx/tube_pa_3)
TUBE_LAUNCH_T = TUBE_PA3_T + 15.6  # (the operator's "Launch!" 15.6 s into it: the catapult fires on it)
start_farp = {
    "stage": "start", "id": "farp", "name": "THE LAUNCH TUBES",
    "about": "Deep in the east mountain, the launch tubes: the sirens going, the sea boiling. The flight catapulted down the bores and out of the mountain's face, along to the wall.",
    "intro": "boot", "service": {"kind": "farp"},
    "entry": {"mode": "ground"}, "exit": {"mode": "noe", "at": "role:town.wall"},
    "facts": [{"en": "START: THE EAST MOUNTAIN'S LAUNCH TUBES", "ja": "出撃：東山の射出口", "when": "brief"}],
    "points": {"start": "role:start.farp", "start_heading": TUBES_OUT, "home": "role:start.rear"},
    "beats": [
        {"id": "start_farp", "objective": "STAND BY IN THE TUBES", "key": "WAIT FOR TAKA-1", "waypoint": "role:town.wall", "pilot": "wait", "director": "town",
         "lead": {"mode": "hold", "to": "start"},
         # (the attack already on as they launch, the sirens going: the Developer's playtest 2026-11-06, #3 and #4)
         # THE SEQUENCE (the Developer 2026-11-08: "do a startup sequence, flashing lights klaxons etc, launch count down from the
         # tube operator etc, sell the ambience and immersion"): the bores' lights to red and the beacons turning, the klaxon
         # (SeawallSite.tube_seq 1); the tube operator over the tannoy (audio/sfx/tube_pa_*: GPT's PA room); CP and Taka-1 on the
         # radio over it; the clamps; the catapult charging; the count; on "Launch!" (15.6 s into tube_pa_3) the catapult.
         # (every cue at its own time, no "+": one waiting on the radio held the rest back and they all fired at once)
         "cues": [[0.0, "cat_lock"], [0.0, "air_raid"], [0.0, "wall_breakable", False], [0.0, "tube_seq", 1], [0.5, "tube_sfx", "tube_pa_1", -6.0], [2.0, "tube_sfx", "tube_pa_1_ja", -8.0],  # (the Japanese over the English, a beat behind: the Developer 2026-11-09)
                  [2.0, "urgent", "st_sw_cp_launch"], [8.6, "say", "st_sw_01_launch"], [14.7, "park", False],
                  # (TIMED TO THE OPERATOR, the Developer 2026-11-13: "time the clamp locking and sound effects and catapult launch a bit
                  # better"; the clip's words by speech-to-text: tube_pa_2 "Foot clamps locked" 1.3 s in, "Pressure rising" 6.2; tube_pa_3
                  # "Five" 6.9, "Launch" 15.6): the foot clamps bang shut left, right, just before he says so; the catapult charges as the
                  # pressure rises, then again up through the count to peak on "Launch!", the clamps let go with a bang, and it fires.)
                  [13.5, "tube_sfx", "tube_pa_2", -5.0], [14.3, "tube_sfx", "rs_clamp", 2.0, 0.5], [14.65, "tube_sfx", "rs_clamp", 1.0, 0.5], [15.5, "tube_sfx", "tube_pa_2_ja", -7.0],
                  [19.6, "tube_sfx", "tube_charge", -9.0, 0.1],
                  [TUBE_PA3_T, "tube_sfx", "tube_pa_3", -3.0], [TUBE_LAUNCH_T + 2.0 - 16.45, "tube_sfx", "tube_pa_3_ja", -5.0],
                  [TUBE_LAUNCH_T - 9.0, "tube_sfx", "tube_charge", -2.0, 0.2], [TUBE_LAUNCH_T - 0.08, "tube_sfx", "rs_clamp", 3.0, 0.7], [TUBE_LAUNCH_T, "catapult", 150.0]],
         "until": {"all_cues": True, "t": TUBE_LAUNCH_T + 0.5}, "next": "start_farp_go"},
        {"id": "start_farp_go", "objective": "TO THE WALL", "key": "FOLLOW TAKA-1 - NOE, FULL BOOST", "plan_label": "THE WALL",
         "waypoint": "role:town.wall", "pilot": "follow", "director": "town", "start": "start", "start_heading": "start_heading",
         "lead": plan("role:town.wall", speed=140.0, agl=10.0, end="through", via=[TUBES_OUT]),
         "cues": [[0.0, "park", False], [16.0, "tube_seq", 3], [2.0, "say", "st_sw_ev_shelter"], [12.0, "urgent", "st_sw_cp_landfall"], [8.0, "fleet_fire", True], [14.0, "say", "st_rf_03_transit"], [22.0, "say", "st_sw_cp_fleet"], [30.0, "say", "st_sw_01_landfall"],  # (THE LAUNCH TUBES: down the bores and out of the mountain)
                  # (THE FIRST FORT-CLASS 40 s into the flight to the wall, was the hold's 120 s, the Developer 2026-11-28: "just start them
                  # arriving 2-3 mintues earlier to compensate" for their walk in from deep water: 1df2b1ce4)
                  [40.0, "fort_go", "", 1, False, 1], [40.0, "fort_keep", 1, 60.0]],
         "until": {"arrive": 700.0}, "next": "@next"},
    ],
}

# THE BOX HANGAR (the Developer 2026-12-04: "sewall defence mission, the tube is cool, but id like to go back to the basic
# rectangular box hanger and a quicker sequecne, the tubes can go to a space mission one day in the future. Just basic room,
# blast directors, room for 4 TSFs to launch at a time. Mission starts with 4 TSfs going, then we move into position and launch
# shortly after"; "note the rails on the ground, launch catapult platforms for each foot I think we step on"): THE SEAWALL's start
# now, variant "hangar" (scripts/seawall_hangar.gd, at the tubes' own site: the zone's "gallery"; SeawallSite.launch_of reads the
# pick). The tubes above stay as variant "farp", rolled only when forced.
# The flight stands in the second row (HANGAR_ROW2 m in from the mouth line, behind the blast deflectors), SHIDEN on the four
# launch spots ahead (other_wing "park_hangar"). THE SEQUENCE: the alarm and the deflectors up; SHIDEN's four shot down the rails
# and out (HANGAR_FIRST_T); the deflectors down and the order to move up (the AI wing walks after it's been said: "+"); the
# flight on its plates ("until": hangar, SeawallHangar.flight_ready; HANGAR_WAIT s at most, then it goes without whoever isn't);
# the clearance (the deflectors up, CP's "cleared to launch", HANGAR_CLEAR s) and the shot. Then the tubes' own TO THE WALL beat.
_gal = next(f for f in zone["features"] if f.get("type") == "gallery")
_out = math.radians(_gal.get("yaw", 90.0))
_in = (-math.sin(_out), math.cos(_out))  # (the way in: SeawallSite.tube_in)
HANGAR_ROW2 = 140.0  # (SeawallHangar.ROW2_D)
HANGAR_SPOT = 95.0  # (SeawallHangar.SPOT_D)
HANGAR_START = [round(_gal["c"][0] + _in[0] * HANGAR_ROW2, 1), round(_gal["c"][1] + _in[1] * HANGAR_ROW2, 1)]
HANGAR_FIRST_T = 6.0  # (the cockpit's boot takes the first 4 s: the screens are up at 3.6, Embark B_FEED)
HANGAR_WAIT = 75.0
HANGAR_CLEAR = 5.6  # (CP's "cleared to launch" is 5.2 s)
HANGAR_V = 110.0  # (SeawallHangar.CAT_V: m/s at the mouth)
SHIDEN_FORM = [725, -8700]  # (its own stretch: behind the wall east of the middle, about where its station off TAKA's lead will be once TAKA's at the wall.
# Till 2026-12-10 it waited over the water off the hangar's mouth and joined TAKA's lead at launch: the station 1.4 km beside a lead
# still at the mountain was up the cliffs, and SHIDEN flew up them; the Developer: "theres literally no reason for one to be there")
start_hangar = {
    "stage": "start", "id": "hangar", "name": "THE HANGAR",
    "about": "In the east mountain's launch hangar, the sirens going, the sea boiling. Shiden Flight is shot out of the mouth first; the flight steps onto the catapults and follows, along to the wall.",
    "intro": "boot", "service": {"kind": "none"},  # (no reloading frames, trucks or crew in the lanes: "just basic room"; the machines walk and are shot down them)
    "entry": {"mode": "ground"}, "exit": {"mode": "noe", "at": "role:town.wall"},
    "facts": [{"en": "START: THE EAST MOUNTAIN'S LAUNCH HANGAR", "ja": "出撃：東山の発進格納庫", "when": "brief"}],
    "points": {"start": HANGAR_START, "start_heading": TUBES_OUT, "home": "role:start.rear"},
    "beats": [
        {"id": "start_hangar", "objective": "STAND BY IN THE HANGAR", "key": "WALK ONTO YOUR CATAPULT PLATES", "waypoint": "role:town.wall", "pilot": "wait", "director": "town",
         "lead": {"mode": "hold", "to": "start"},
         "cues": [[0.0, "hangar_seq", 1], [0.0, "air_raid"], [0.0, "wall_breakable", False], [0.0, "ow_hold", SHIDEN_FORM],
                  [3.9, "urgent", "st_sw_sd_launch"], [HANGAR_FIRST_T, "hangar_first"],
                  [HANGAR_FIRST_T + 2.6, "hangar_seq", 2], [HANGAR_FIRST_T + 2.8, "urgent", "st_sw_cp_moveup"], ["+1.2", "hangar_walk"]],
         "until": {"hangar": True, "t": HANGAR_WAIT}, "next": "start_hangar_clear"},
        {"id": "start_hangar_clear", "objective": "LAUNCH", "key": "ON THE CATAPULT - STAND BY", "waypoint": "role:town.wall", "pilot": "wait", "director": "town",
         "lead": {"mode": "hold", "to": "start"},
         "cues": [[0.0, "hangar_seq", 3], [0.0, "tube_sfx", "tube_charge", -6.0, 0.15], [0.3, "urgent", "st_sw_cp_launch"],
                  [HANGAR_CLEAR - 0.3, "say", "st_sw_01_launch"], [HANGAR_CLEAR, "catapult", HANGAR_V]],
         "until": {"all_cues": True, "t": HANGAR_CLEAR + 0.3}, "next": "start_farp_go"},
        # (TO THE WALL: the tubes' own beat, word for word but the lamps' cue: _hangar_go below)
    ],
}


def _hangar_go():
    """The hangar's TO THE WALL beat: the tubes' start_farp_go as it stands in data/sorties/seawall/start_farp.json (written
    above; read off the disk as it once carried hand edits, the first Fort-class's "fort_go" / "fort_keep"), so both launches go on into the
    same mission; the tubes' lamps cue out, the hangar's in; "park" late (the catapults let each AI machine go themselves,
    SeawallHangar._release: this is for one that never got to its plates)."""
    p = os.path.join(OUT, "start_farp.json")
    src = json.load(open(p, encoding="utf-8"))["beats"] if os.path.exists(p) else start_farp["beats"]
    go = json.loads(json.dumps(next(b for b in src if b["id"] == "start_farp_go")))
    cues = [c for c in go["cues"] if c[1] not in ("tube_seq", "park")]
    # (SHIDEN's "ow_hold" stays on to the wall: off at town_arrive, TAKA there)
    go["cues"] = cues + [[12.0, "park", False], [4.0, "hangar_seq", 4]]
    return go


start_hangar["beats"].append(_hangar_go())

town = json.load(open(os.path.join(ROOT, "data", "sorties", "refugee", "town_large.json"), encoding="utf-8"))
for k in ("formations", "merge", "weight", "threat", "needs", "else"):
    town.pop(k, None)
# (duration 1500 s, was 960: THE BREACH comes ~18 min into the hold, with people still in the city for the BETA)
# ("plain": REFUGEE's extras off: no ammunition truck, no convoy escort, no sector calls, no pair sent on town jobs, no
# square / lot / exit marks; the Developer 2026-11-04: "remove refugee leftovers")
# (duration 720 s, was 1500: the evacuation's ordered in THE SURGE now, ~10 min before the city falls; paced over 1500 s only
# 6 of the 16 convoys ever left, whatever the flight did. waiting0 0.45, was 0.25: 8 min of siege, the square's already
# filling when the order comes: 2026-11-05 audit)
# (THE SHELTERS, the Developer 2026-11-06: nobody's at the square till the wall's breached: Evac "shelters"; 6 convoys, ~40 s apart, seats for
# ~1,300 of the 4,800: most never get out)
# (SHIOMI'S PEOPLE 4,800 -> 15,000, the Developer 2026-11-28: "increase the number because 4000 ish isnt much for a town that size"; the buses
# stay the six that were ever coming (~1,300 seats): most never get out: c238a39fc)
# (THE BUS STOPS, the Developer 2026-12-05: "civilians just path to a nearby bus collection point to try and get on a bus. Since they first come
# from an EVAC shelter, it should limit the amount of pathfinding required": shelter -> its stop -> a bus, Evac "stops" (scripts/evac_stops.gd): cf4464339)
CIVILIANS = 15000
CIV_TXT = "{:,}".format(CIVILIANS)
town["evac"] = {"siren": "evac_siren_classic",  # (TRIAL, the Developer 2026-11-08: "the more classic longer air raid siren, long drawn out one"; "evac_siren" the old)
                 "civilians": CIVILIANS, "mix": ["bus", "bus", "evac_truck", "bus"], "waiting0": 0.0, "duration": 360.0, "convoys_max": 6, "plain": True, "shelters": True, "stops": True,
                "voices": "res://data/town_voices.json"}
# THE CARS (the Developer 2026-11-04: "refugees should get onto the street and start loading into buses, cars etc trying to
# flee"): CivTraffic's queue parked nose to tail up the expressway in the city, loading, and sent off south down it in bursts
# through the hold (the "civ_cars" cues, a lull's end): Quaternius' cars and the Meshy ones; no roadblock: the road south
# is open (the ones that get out, get out).
CARS_Q = ["civ_qc_basic_w", "civ_qc_basic_s", "civ_qc_basic_n", "civ_qc_hatch_r", "civ_qc_hatch_g", "civ_qc_tall_w", "civ_qc_tall_b",
          "civ_qc_taxi", "civ_sedan_w", "civ_kei_w", "civ_van_w"]
town["evac"]["traffic"] = {"cap": 28, "kinds": CARS_Q,
                           "route": [[round(road_x(z)), round(z)] for z in (-7500.0, -6600.0, -5200.0, -3000.0, 0.0, 3000.0)]}
# (THE EVACUATION WAITS, the Developer 2026-11-05: "evac happens before wall is breached, leave it until things are looking
# dire as the mission starts casual defence": the briefing's a routine wall defence; the evacuation's ordered at THE SURGE)
town["about"] = "Shiomi behind the wall: ~" + CIV_TXT + " people, sent down to the public shelters as the sirens start. The wall has held every landing so far; the flight holds it where each wave hits."
town["facts"] = [{"en": "TOWN: SHIOMI", "ja": "対象：潮見", "when": "brief"},
                 {"en": "CIVILIANS: ~" + CIV_TXT + " IN TOWN", "ja": "市民：約%d名" % CIVILIANS, "when": "brief"},
                 {"en": "THE WALL HAS HELD EVERY LANDING SO FAR", "ja": "防潮壁はこれまで全ての上陸を退けた", "when": "brief"}]
town["params"] = [["CIVILIANS", "~" + CIV_TXT + " civilians in Shiomi's underground shelters behind the wall; the buses and the expressway south are the way out if it ever comes to that"]]
for st in town.get("briefing", []):
    st["title"] = "SHIOMI - ~" + CIV_TXT + " CIVILIANS BEHIND THE WALL"
    st["line"] = "sw_b_town"  # (its own: THE BIG TOWN's says 1,800, loading in the square; a new count needs a new take)
town["exit"] = {"mode": "any", "at": FRONT}
# THE BREACH's places (SeawallSite._breach_points sets them from the first hole; these stand in till then)
town["points"] = dict(town.get("points", {}), sw_breach=[0, -8530], sw_city=[600, -7400])
XFADE_S = 2.5  # (Story.MUSIC_XFADE: the hold's track fading out before Siege Pulse starts)
# THE EARLY ORDER's cues ("evac_when"): the shelters up and running for the buses while the wall still stands
EVAC_EARLY = [[0.0, "evac_start"], [0.0, "evac_alerts", True], [0.2, "evac_cam", "muster", "EVAC CONTROL - SHIOMI", "THE WALL IS FAILING - THE SHELTERS ARE OPENING"],
              [3.0, "urgent", "st_sw_ev_start"], [20.0, "civ_cars", 6], [32.0, "say", "st_sw_cp_hold"]]
BREACH_S = SIEGE_S + XFADE_S - 60.0  # (THE BREACH, then the last minute: the withdrawal starts as Siege Pulse ends)
SURGE_S = 480.0  # (THE SURGE's length: the wall still up then has held. The buses can't clear 15,000 in any hold, ~14 % by then: a held wall keeps the rest safe where they are)
WALL_LOST_CITY = 6  # (THE BREACH ends when this many segments are down, the town's empty, or its time's up)



def burner(x):
    """A Heavy Laser-class that burns the wall: up out of the surf at x in 7 s, its first charge BURN_FIRST s after."""
    return {"x": x, "z": -9980 - max(0, x - 2000) * 0.3, "first": BURN_FIRST, "wall": True, "rise": 7.0}


BURN_FIRST = 35.0
town["beats"] = [
    {"id": "town_arrive", "objective": "ON TO THE WALL", "key": "FOLLOW TAKA-1 - LAND ON THE WALKWAY",
     "waypoint": FRONT, "no_mark": True, "pilot": "follow", "director": "town", "start": "@prev_exit", "start_heading": FRONT,
     "lead": plan(FRONT, speed=120.0, agl=20.0),
     "cues": [[0.0, "convoy_call"], [0.0, "wall_breakable", False], [0.0, "ow_hold", False], [16.0, "say", "st_sw_01_on_wall"]],
     "until": {"arrive": 300.0, "t": 90.0}, "next": "town_hold"},
    # LANDFALL and THE SIEGE: the Destroyer-class ram at 25 s, the waves building; one Fort-class at 5 min when two or more
    # are rolled (one is always kept for THE SURGE: it carries the Laser-class).
    {"id": "town_hold", "objective": "HOLD THE WALL", "key": "GET BEHIND THE DESTROYER-CLASS",
     "waypoint": FRONT, "no_mark": True, "pilot": "fight",
     "director": "town", "start": "role:town.wall", "start_heading": FRONT,
     "lead": plan(FRONT),
     "cues": [[0.0, "music"] + MUSIC_HOLD, [0.0, "convoy_call"], [0.0, "wall_breakable", False], [0.0, "ow_mode", "flank"], [2.0, "army_net", "army"],
              [0.0, "fleet_fire", True], [4.0, "say", "st_sw_bat_fire"], [15.0, "say", "st_sw_01_fleet"], [45.0, "say", "st_sw_bat_rockets"],
              # (the Developer's playtest 2026-11-06: "Have 1 fort class show up after the first 2 minutes, then keep them trickling in")
              # (the first now goes in TO THE WALL (start_farp_go), the keeps 240/380 s -> 90/230 s, the Developer 2026-11-28: "just start them
              # arriving 2-3 mintues earlier to compensate": 1df2b1ce4)
              [90.0, "fort_keep", 2, 45.0], [230.0, "fort_keep", 3, 35.0],
              [440.0, "say", "st_sw_bat_reload"]],
     "until": {"t": 480.0, "breach_to": "town_breach"}, "next": "town_surge"},
    # (THE DIVERT to the lift pad and BACK OUT dropped, the Developer 2026-11-08: the trucks come to the wall instead)
    # THE SURGE: the waves at their worst, the rest of the Fort-class (the first carrying the Laser-class), the Heavy
    # Laser-class let loose. The wall falls only if the BETA bring it down (from 2 min in); still up after SURGE_S and it has
    # HELD (the Developer 2026-12-29: "Add a held ending. BETA must break it themselves; survive to a set time and you win"; it was
    # breached by force at 5 min before that). The countdown on the HUD is that set time.
    {"id": "town_surge", "objective": "HOLD THE WALL", "key": "THEY'RE ALL COMING - HOLD",
     "waypoint": FRONT, "no_mark": True, "pilot": "fight",
     "director": "surge", "start": "role:town.wall", "start_heading": FRONT,
     "lead": plan(FRONT), "timer": SURGE_S,
     # (THE EVACUATION ordered here, the waves at their worst: "evac_start", control's call, the alerts, the cars out)
     # (the wall can go 1.5 min in, as the first Heavy Laser-class comes, what THE HOLD wore down braced to 40 %: the Developer 2027-01-01,
     # "seawall is probably too easy now theres no scripted breach"; 2 min in and half till then. At once and a quarter was tried: gone 52 s
     # and 1:45 into the surge in 2 of 5 flights, before hunting anything could matter)
     # (THE WALL BURNERS, the same day: after the one that goes for the A-10s and the fleet, more come up out of the surf east of the
     # middle, where CP's and One's calls put them, each after the wall alone: left standing, they burn it through)
     "cues": [[0.0, "convoy_call"], [0.0, "ow_hold", False], [0.0, "ow_mode", "hunt"], [90.0, "wall_breakable", True, 0.4], [0.5, "urgent", "st_sw_cp_surge"], [8.0, "say", "st_sw_01_surge"],
              [25.0, "ally_spawn", "a10"], [27.0, "urgent", "st_sw_cp_a10"], [36.0, "say", "st_sw_01_a10"],
              [90.0, "heavy_go", 6.0],
              [170.0, "heavy_raise", [burner(2000)], True], [250.0, "heavy_raise", [burner(2700)], True],
              [320.0, "heavy_raise", [burner(1700), burner(3000)], True],
              [0.0, "fleet_fire", True], [0.0, "army_net", "army"], [60.0, "fleet_aim", "forts", [0, -10500], 5000.0],
              # (the Fort-class ramp, the Developer 2026-11-08: "put more fort class out the longer mission goes on so breaches are inevitable", then "more and more and more")
              # (the go and keeps 20/20/90/180/260 s -> 0/0/20/60/140 s, the Developer 2026-11-28: "just start them arriving 2-3 mintues earlier to compensate": 1df2b1ce4)
              [0.0, "fort_go", "", 1, True], [0.0, "fort_keep", 3, 40.0], [20.0, "fort_keep", 4, 35.0], [60.0, "fort_keep", 5, 30.0], [140.0, "fort_keep", 6, 25.0],
              [61.0, "say", "st_sw_cp_fleet_forts"], [120.0, "fleet_aim", "forts", [0, -10000], 5000.0],
              [180.0, "fleet_aim", "forts", [0, -9800], 5000.0], [240.0, "fleet_aim", "forts", [0, -9600], 5000.0],
              [210.0, "say", "st_sw_bat_out"],
              # (THE EVACUATION ORDERED WHEN THE WALL'S FAILING, the Developer 2026-11-22: "start the evac sooner, when it's looking clear
              # that the defence isn't going well": 0 of 4,800 got out when the order waited for the breach, the shelters 1.2-2.6 km
              # from the square; GPT: 2 segments under 40 %, the convoys' timetable 360 s; armed once the surge's calls are said, 70 s
              # at the latest: armed at 125 s it fired at 130 s and the wall broke 9 s on, 0 saved again)
              [10.0, "evac_when", 2, 0.4, 60.0, EVAC_EARLY]],
     "until": {"breach_to": "town_breach", "t": SURGE_S}, "next": "town_wall_held"},
    # THE WALL HELD: HOLD OUT's (variant.json "hold"."end"; its own id, so the two never meet), then
    # the way home without THE WITHDRAWAL or 01's "we still couldn't hold it" (rtb_held). The wall can't go once it's won.
    {"id": "town_wall_held", "objective": "THE WALL HELD", "key": "SHIOMI IS SAFE - STAND BY",
     "waypoint": FRONT, "no_mark": True, "pilot": "fight", "start": "role:town.wall", "start_heading": FRONT, "lead": plan(FRONT),
     "cues": [[0.0, "wall_breakable", False], [0.0, "evac_close", True], [0.0, "hunt_done"], [0.0, "mark_end", "L"], [0.5, "urgent", "st_sw_cp_held"]],
     "until": {"all_cues": True, "t": 14.0}, "next": "rtb_held"},
    # THE BREACH: they pour through the hole into Shiomi; the Destroyer-class level it as they go, the rest kill and feed
    # on the crowds; the flight down off the wall into the streets to keep them off the people and the road out.
    {"id": "town_breach", "objective": "THEY'RE THROUGH - INTO THE CITY", "key": "KEEP THEM OFF THE PEOPLE",  # (no "follow": Taka-1 may be gone by now, the Developer 2026-11-08 "instructions unclear at this point")
     "waypoint": "sw_breach", "marker_label": "THE BREACH", "pilot": "fight",
     "director": "city", "start": "role:town.wall", "start_heading": "sw_city", "line_posts": False,
     "lead": plan("sw_city", speed=120.0, agl=14.0),
     "cues": [[0.0, "evac_start"], [0.0, "evac_alerts", True], [0.2, "evac_cam", "muster", "EVAC CONTROL - SHIOMI", "THE WALL IS BREACHED"], [12.5, "urgent", "st_sw_cp_breach"], [0.0, "ow_hold", False], [0.0, "frame_all", False], [0.0, "breach_force", FRONT], [0.0, "ow_mode", "hunt"],
              [0.0, "fleet_fire", True], [0.0, "army_net", "army"], [0.0, "fleet_aim", BEACH_PTS], [0.0, "fort_keep", 7, 20.0], [45.0, "fort_keep", 9, 18.0], [105.0, "fort_keep", 11, 15.0], [120.0, "fort_keep", 13, 12.0], [0.0, "music"] + MUSIC_CLIMAX, [XFADE_S + 1.0, "music_after"] + MUSIC_CITY,
              [0.0, "music_swell", 3.0, 8.0], [0.2, "pour"], [0.2, "raze", 6000.0],
              [20.5, "urgent", "st_sw_cp_city"], [26.5, "say", "st_sw_01_city"], [20.0, "civ_cars", 6], [90.0, "civ_cars", 6],
              # (THE SPREADING BREACHES and THE CITY OVERWHELMED, the Developer 2026-11-21: "an eventual grim last stand when a breach
              # is made (that become more breaches) and a rapidly overwhelmed city": three more holes at least 250 m from the others,
              # and BETA put straight into the streets round the crowds as they come up out of the shelters)
              [18.0, "overrun"], [40.0, "breach_force", FRONT, True], [75.0, "breach_force", FRONT, True], [110.0, "breach_force", FRONT, True]],
     # (at least 3 min of it: 44 s in one of 2 full runs, 2026-11-06)
     "until": {"wall_lost": WALL_LOST_CITY, "wall_lost_after": BREACH_S, "town_empty": True, "t": BREACH_S}, "next": "@next"},
]

exit_fb = json.load(open(os.path.join(ROOT, "data", "sorties", "refugee", "exit_fallback.json"), encoding="utf-8"))
for k in ("formations", "weight", "threat", "needs", "else", "briefing"):
    exit_fb.pop(k, None)
exit_fb["about"] = "The wall's lost: hold a last minute for the convoys still on the road, then the withdrawal south down the expressway, Shiomi left to them."
exit_fb["facts"] = [{"en": "IF THE WALL FALLS, WITHDRAW SOUTH", "ja": "防潮壁陥落時は南へ撤退", "when": "brief"}]
exit_fb["exit"] = {"mode": "any", "at": "role:town.exit"}
exit_fb["beats"] = [
    {"id": "exit_wall_last", "objective": "THE CITY IS FALLING - ONE MORE MINUTE", "key": "THE LAST CONVOYS ARE ON THE ROAD",
     "waypoint": "sw_city", "no_mark": True, "pilot": "fight",
     "director": "last", "start": "sw_city", "start_heading": "sw_city", "lead": plan("sw_city"), "timer": 60.0, "line_posts": False,
     "cues": [[0.0, "evac_last"], [0.3, "urgent", "st_sw_cp_wall_lost"], [22.0, "say", "st_sw_02_hear"], [42.0, "urgent", "st_sw_ev_cutoff"]],  # (the Developer 2026-11-09: "I want this to be really horrific for the player")
     "until": {"timer": True, "town_empty": True}, "next": "exit_wall_go"},
    {"id": "exit_wall_go", "objective": "WITHDRAW SOUTH", "key": "FOLLOW TAKA-1 - DOWN THE EXPRESSWAY", "waypoint": "role:town.exit", "pilot": "follow",
     "start": "sw_city", "start_heading": "role:town.exit",
     "lead": plan("role:town.exit", speed=130.0, agl=14.0, end="through", via=["role:town.lot"]),
     "cues": [[0.0, "evac_close"], [0.0, "ow_mode", False], [0.0, "hunt_done"], [0.0, "mark_end", "F"], [0.3, "urgent", "st_sw_gn_withdraw"], [19.0, "urgent", "st_sw_02_left"], [24.5, "urgent_heard", "st_sw_gn_reply", "st_sw_02_left"],  # (the Developer 2026-11-09: "have the withdrawal come from a senior officer", "pilot dialogue about how theyve failed")
              # ("urgent_heard": GN's "I am aware of that." only if 02's protest was heard, the Developer's playtest 2026-11-28 #16 "aware of what": bdae16aa0)
              [29.0, "say", "st_sw_01_withdraw"], [38.0, "say", "st_sw_03_failed"], [46.0, "say", "st_sw_wall_thanks"], [58.0, "say", "st_sw_01_dontlook"], [70.0, "say", "st_sw_03_bus"]],
     "until": {"arrive": 500.0, "t": 120.0}, "next": "@next"},
]

HOME = plan("home", speed=140.0, agl=12.0, end="land", via=["role:rtb.this.back"])
rtb_home = json.load(open(os.path.join(OUT, "rtb_home.json"), encoding="utf-8")) if os.path.exists(os.path.join(OUT, "rtb_home.json")) else None
rtb_home = {
    "stage": "rtb", "id": "home", "name": "RTB",
    "about": "South to the rear FARP down the expressway; the wind-down, then the debrief.",
    "entry": {"mode": "any"}, "exit": {"mode": "any"},
    "beats": [
        # (the Developer's playtest 2026-11-21: "well done? seriously CP?" after the city fell: st_sw_cp_rtb's "Well done" cut, the
        # verdict by the share saved says how it went; "ive not withdrawn yet shouldnt have the option to backspace out of mission": the
        # key no longer offers BACKSPACE from the beat's start, the wind-down's own prompt does once it's on)
        {"id": "rtb_home", "objective": "RTB - THE REAR FARP", "key": "FOLLOW TAKA-1", "waypoint": "home", "pilot": "follow",
         "start": "@prev_exit", "start_heading": "home", "lead": HOME,
         "cues": [[0.0, "supply_watch", False], [1.0, "evac_verdict"],
                  ["+1.0", "say", "st_sw_01_grief"], ["+0.5", "winddown", 30.0, 45.0]],
         "until": {"winddown": True, "t": 120.0}, "next": "rtb_end"},
        {"id": "rtb_held", "objective": "RTB - THE REAR FARP", "key": "FOLLOW TAKA-1", "waypoint": "home", "pilot": "follow",
         "start": "@prev_exit", "start_heading": "home", "lead": HOME,  # (THE WALL HELD: rtb_home without 01's grief or the evacuation's verdict: the town's safe)
         "cues": [[0.0, "supply_watch", False], [1.0, "winddown", 30.0, 45.0]],
         "until": {"winddown": True, "t": 120.0}, "next": "rtb_end"},
        {"id": "rtb_end", "objective": "RTB - THE REAR FARP", "key": "FOLLOW TAKA-1", "waypoint": "home", "pilot": "follow",
         "start": "@prev_exit", "start_heading": "home", "lead": HOME, "cues": [[0.0, "end_sortie", 1.0]]},
        {"id": "rtb_abort", "objective": "WITHDRAW - SHIOMI IS ABANDONED", "key": "FOLLOW TAKA-1 - NOE, HOME", "waypoint": "home", "pilot": "follow",
         "start": "@prev_exit", "start_heading": "home", "lead": HOME,
         "cues": [[0.0, "supply_watch", False], [0.0, "evac_follow", False], [0.0, "evac_abandon"], [0.0, "mark_end", "X"], [0.0, "music_cut"],
                  ["+0.4", "urgent", "st_rf_cp_abort"], ["+0.3", "say", "st_rf_03_abort"], ["+0.6", "say", "st_rf_02_sorry"], ["+0.5", "winddown", 30.0, 45.0]],
         "until": {"winddown": True, "t": 130.0}, "next": "rtb_end"},
        {"id": "rtb_lost", "objective": "FALL BACK - SHIOMI IS LOST", "key": "FOLLOW TAKA-1 - NOE, HOME", "waypoint": "home", "pilot": "follow",
         "start": "@prev_exit", "start_heading": "home", "lead": HOME,
         "cues": [[0.0, "supply_watch", False], [0.0, "evac_follow", False], [0.0, "evac_abandon"], [0.0, "mark_end", "X"], [0.0, "music_cut"],
                  [0.0, "callouts", "off"], [2.5, "urgent", "st_sw_ev_none"], ["+0.4", "urgent", "st_rf_cp_none"],
                  ["+0.3", "say", "st_rf_01_pullback"], ["+0.6", "say", "st_rf_03_burning"], ["+0.6", "say", "st_rf_02_sorry"],
                  ["+0.5", "winddown", 30.0, 45.0]],
         "until": {"winddown": True, "t": 140.0}, "next": "rtb_end"},
    ],
}

template = {
    "id": "seawall",
    "name": "THE SEAWALL",
    "board_art": "res://assets/board/seawall.png",  # (its own card art, lore accurate, Lobby report 2026-12-01 #15: "Redo the artwork for each mission": bce2303ce)
    "name_ja": "防潮壁防衛",
    "difficulty": "B", "difficulty_name": "HARD", "simulation": False, "order": 6, "category": "sortie",
    "_doc": "THE SEAWALL (docs/missions/seawall_design.md): hold the wall over Shiomi while its people go south; it falls only if the BETA break it. "
            "Its grade is rolled and hidden. Written by tools/sortie/gen_seawall.py.",
    "sortie": "seawall",
    "zone": "seawall", "zones": {"seawall": 1},
    "player_wing": "TAKA",
    "radio_alias": {"cp_down_four": ["cp_down_four_{flight}", "cp_down_four_taka"], "signal_lost_04": ["signal_lost_04_{flight}", "signal_lost_04_taka"], "grief_01a": ["grief_01b"]},
    "description": "The BETA are coming out of the sea at Shiomi's wall. Launch from the mountain, hold the wall as long as it stands, "
                   "and buy the people on the expressway every minute you can. The wall may not hold.",
}


# SHIDEN (the Developer 2026-11-03: "two flights of 8 rotating ... they will all be rookies and pilots, so the attrition rate
# should be high"): THE OTHER FLIGHT (scripts/other_wing.gd) in formation, always; its station 1.4 km along the wall from
# the flight's lead, on the side toward the wall's middle ("toward"): it holds its own stretch as the fight moves. Parked
# behind the flight in the launch gallery. All rookies and pilots. It rearms at the lift pad's frames as the flight does.
ow_base = json.load(open(os.path.join(ROOT, "data", "sorties", "laserjagd_anime", "other_wing.json"), encoding="utf-8"))
other_wing = {k: v for k, v in ow_base.items() if k not in ("formation", "loadouts")}
other_wing["_doc"] = ("THE SEAWALL's second flight, SHIDEN (written by tools/sortie/gen_seawall.py): in formation, its station 1.4 km along "
                      "the wall from the flight's lead toward the wall's middle; rookies and pilots; parked behind the flight in the gallery.")
other_wing["chance"] = {"C": 1.0, "B": 1.0, "A": 1.0, "S": 1.0}
other_wing["classes"] = {"C": ["PILOT", "PILOT", "ROOKIE", "ROOKIE"], "B": ["PILOT", "ROOKIE", "ROOKIE", "ROOKIE"],
                         "A": ["PILOT", "ROOKIE", "ROOKIE", "ROOKIE"], "S": ["ROOKIE", "ROOKIE", "ROOKIE", "ROOKIE"]}
other_wing["park"] = [[-45.0, 32.0], [-15.0, 32.0], [15.0, 32.0], [45.0, 32.0]]  # (behind the flight in the upper row's four bores)
other_wing["formation"] = {"station": [1400.0, 0.0, 0.0], "station_kill": [1400.0, 0.0, 0.0], "toward": [0.0, -9000.0]}
# (THE BOX HANGAR: on the four launch spots ahead of the flight, the first to go: OtherWing "park_hangar")
other_wing["park_hangar"] = [[x, -(HANGAR_ROW2 - HANGAR_SPOT)] for x in (-45.0, -15.0, 15.0, 45.0)]
# THE ROTATION: it never leaves the wall on its own (no bingo / dry / broken withdrawal): its pilots rearm one by one at
# the lift pad's frames (Resupply, "other_wing") and come back; the flight's exit is its exit.
other_wing["bingo"] = 0.0
other_wing["dry"] = 0.0
other_wing["broken"] = 9


def _cues_in_order(st):
    """Every beat's cues sorted by their time (they run in turn: one listed after a later one waits for it)."""
    for b in st.get("beats", []):
        if "cues" in b and all(isinstance(c[0], (int, float)) for c in b["cues"]):
            b["cues"] = sorted(b["cues"], key=lambda c: c[0])


for _st in (start_farp, start_hangar, town, exit_fb, rtb_home):
    _cues_in_order(_st)


def write(path, d):
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(d, f, ensure_ascii=False, indent=1)
        f.write("\n")


os.makedirs(OUT, exist_ok=True)
if "--only-hangar" in sys.argv:
    # (2026-12-04: the mission's files on disk carry hand edits this script would write over (the board art, "urgent_heard",
    # the first Fort-class's cues, town_large's), so THE BOX HANGAR went in without re-writing them: only its own start module,
    # and its two keys patched into the files as they stand. 2026-12-05: the script brought level with the data, a full run
    # writes the committed files byte for byte.)
    sj = json.load(open(os.path.join(OUT, "sortie.json"), encoding="utf-8"))
    for st in sj["stages"]:
        if st["id"] == "start":
            st["variants"] = ["hangar", "farp"]
    for g in sj["grades"].values():
        if isinstance(g, dict) and "weights" in g:
            g["weights"]["start"] = {"hangar": 1}
    write(os.path.join(OUT, "sortie.json"), sj)
    ow = json.load(open(os.path.join(OUT, "other_wing.json"), encoding="utf-8"))
    ow["park_hangar"] = other_wing["park_hangar"]
    write(os.path.join(OUT, "other_wing.json"), ow)
    write(os.path.join(OUT, "start_hangar.json"), start_hangar)
    print("wrote the hangar's start module, and its keys into sortie.json and other_wing.json (nothing else)")
    sys.exit(0)
write(os.path.join(OUT, "sortie.json"), sortie)
write(os.path.join(OUT, "start_farp.json"), start_farp)
write(os.path.join(OUT, "start_hangar.json"), start_hangar)
write(os.path.join(OUT, "town_large.json"), town)
write(os.path.join(OUT, "exit_fallback.json"), exit_fb)
write(os.path.join(OUT, "rtb_home.json"), rtb_home)
write(os.path.join(OUT, "other_wing.json"), other_wing)
write(os.path.join(ROOT, "data", "missions", "seawall.json"), template)
print("wrote", OUT, "and data/missions/seawall.json")
