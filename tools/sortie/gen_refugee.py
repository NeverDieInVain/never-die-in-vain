#!/usr/bin/env python3
"""REFUGEE EXTRACTION: writes the sortie type's packs (data/sorties/refugee/*.json) and its template
(data/missions/refugee_evac.json). The packs are data like LASERJAGD's (docs/sortie_modules.md); this
script is just the easiest way to keep thirty of them consistent (beat ids, line ids, the places).

  python tools/sortie/gen_refugee.py

Stages: START (pad / farp / station) -> TOWN (large / small / port) -> THREAT (one / two / sea) ->
SUPPORT (both / army / guns / none: no beats, its cues merge into the hold beats) -> COMPLICATION
(none / breakdown / bridge / lasers / trapped / grapplers) -> EXIT (last / ships / fallback) -> RTB.
Places are role:town.<path> (the rolled town's: the zone role table's "evac" block).
"""
import json
import os

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "data", "sorties", "refugee")

MIX_WAVE = {"tank": 0.56, "warrior": 0.32, "grappler": 0.07, "destroyer": 0.05}
MIX_CHARGE = {"destroyer": 0.45, "tank": 0.4, "warrior": 0.15}
CALLOUTS = {"N": ["st_rf_02_north", "st_rf_03_north"], "E": ["st_rf_02_east", "st_rf_03_east"],
            "S": ["st_rf_02_south", "st_rf_03_south"], "W": ["st_rf_02_west", "st_rf_03_west"]}
MUSIC_HOLD = ["res://audio/lounge_music/NDIV-Battle3.mp3", 0.0, 0.0, 171.4, -2.0, 6.0]
# (the climax ~2 dB over the hold, no more: running_out_of_time_2 is ~1 dB hotter than Battle3 as mastered
# (-14.8 vs -15.7 LUFS); at +6.0 against the hold's -2.0 it came in ~9 dB louder: "the music kept getting louder")
MUSIC_CLIMAX = ["res://audio/music/running_out_of_time_2.mp3", 2.78, 23.427, 115.735, -1.0, 2.0]

packs = {}


def pack(stage, vid, **kw):
    d = {"stage": stage, "id": vid}
    d.update(kw)
    packs["%s_%s" % (stage, vid)] = d
    return d


def wave(group, axis, count, mix=None, rx=300.0, rz=200.0, **kw):
    f = {"group": group, "at": "role:town.axes.%s.from" % axis, "rx": rx, "rz": rz, "count": count, "asleep": True,
         "drift": 0.0, "mix": mix or MIX_WAVE}
    f.update(kw)
    return f


# ---------------------------------------------------------------- START
pack("start", "pad", name="BASE LAUNCH",
     about="Off the airfield's pad: the long run to the town on the deck. The evacuation is already under way when you get there.",
     threat=2, weight={"all": 3},
     entry={"mode": "ground"}, exit={"mode": "noe", "at": "role:town.arrive"},
     intro="board", service={"kind": "pad"},
     facts=[{"en": "LONG TRANSIT", "ja": "長距離進出", "when": "brief"}],
     points={"start": "role:start.pad", "start_heading": "role:town.arrive", "home": "role:start.pad"},
     briefing=[{"line": "rf_b_pad", "title": "DEPLOY - FROM THE AIRFIELD", "chip": 0, "cam": {"fit": ["role:start.pad", "role:town.c"], "pad": 900},
                "do": [{"t": "route", "id": "deploy", "pts": ["role:start.pad", "role:town.via.pad", "role:town.arrive"], "flight": 4, "label": "NOE - LONG TRANSIT", "label_at": 1, "secs": 2.5, "keep": True}]}],
     beats=[
         {"id": "start_pad", "objective": "STAND BY ON THE PAD", "key": "WAIT FOR TAKA-1", "waypoint": "start_heading", "pilot": "wait", "lead": {"mode": "hold", "to": "start"},
          "cues": [[1.0, "say", "st_rf_cp_launch"], [1.0, "say", "st_rf_01_launch"], [1.0, "say", "me_copy"], ["+0.3", "park", False]],
          "until": {"cues": 0.4, "t": 40.0}, "next": "start_pad_up"},
         {"id": "start_pad_up", "objective": "TAKE OFF - FORM ON TAKA-1", "key": "CTRL: NOE FLIGHT", "waypoint": "lead", "pilot": "follow",
          "lead": {"mode": "route", "to": "start_heading", "via": ["role:town.via.pad"], "speed": 80.0, "agl": 14.0},
          "cues": [[0.0, "park", False]], "until": {"airborne": True, "t": 25.0}, "next": "start_pad_transit"},
         {"id": "start_pad_transit", "objective": "TRANSIT - TO {town_name}", "key": "FOLLOW TAKA-1", "waypoint": "lead", "pilot": "follow", "start": "start", "start_heading": "start_heading",
          "lead": {"mode": "route", "to": "start_heading", "via": ["role:town.via.pad"], "speed": 110.0, "agl": 14.0, "pick_up": True},
          # (02's "almost at the town" when it is: the last 2.6 km. CP's st_rf_cp_update, "the first buses are already
          # out", is off the air: the evacuation's clock starts when the flight gets there, nothing's out before)
          "cues": [[6.0, "say", "st_rf_03_transit"], ["when:near:start_heading:2600", "say", "st_rf_02_transit"]],
          "until": {"arrive": 450.0}, "next": "@next"}])

pack("start", "farp", name="FORWARD FARP",
     about="The forward arming and refuelling point: a short run, a full tank over the town.",
     threat=1, weight={"all": 3},
     entry={"mode": "ground"}, exit={"mode": "noe", "at": "role:town.arrive"},
     intro="boot", service={"kind": "farp"},
     facts=[{"en": "FORWARD FARP", "ja": "前進補給点", "when": "brief"}],
     points={"start": "role:start.farp", "start_heading": "role:town.arrive", "home": "role:start.farp"},
     briefing=[{"line": "rf_b_farp", "title": "DEPLOY - FROM THE FARP", "chip": 0, "cam": {"fit": ["role:start.farp", "role:town.c"], "pad": 900},
                "do": [{"t": "route", "id": "deploy", "pts": ["role:start.farp", "role:town.via.farp", "role:town.arrive"], "flight": 4, "label": "NOE", "label_at": 1, "secs": 1.5, "keep": True}]}],
     beats=[
         {"id": "start_farp", "objective": "STAND BY AT THE FARP", "key": "WAIT FOR TAKA-1", "waypoint": "start_heading", "pilot": "wait", "lead": {"mode": "hold", "to": "start"},
          "cues": [[4.2, "say", "st_sj_fp_full"], [4.2, "say", "st_rf_cp_launch"], [4.2, "say", "st_rf_01_launch"], ["+0.3", "park", False]],
          "until": {"cues": 0.4, "t": 40.0}, "next": "start_farp_up"},
         {"id": "start_farp_up", "objective": "TAKE OFF - FORM ON TAKA-1", "key": "CTRL: NOE FLIGHT", "waypoint": "lead", "pilot": "follow",
          "lead": {"mode": "route", "to": "start_heading", "via": ["role:town.via.farp"], "speed": 70.0, "agl": 12.0},
          "cues": [[0.0, "park", False]], "until": {"airborne": True, "t": 25.0}, "next": "start_farp_go"},
         {"id": "start_farp_go", "objective": "TRANSIT - TO {town_name}", "key": "FOLLOW TAKA-1", "waypoint": "lead", "pilot": "follow", "start": "start", "start_heading": "start_heading",
          "lead": {"mode": "route", "to": "start_heading", "via": ["role:town.via.farp"], "speed": 95.0, "agl": 12.0, "pick_up": True},
          "cues": [[6.0, "say", "st_rf_03_transit"], ["when:near:start_heading:2600", "say", "st_rf_02_transit"]],
          "until": {"arrive": 400.0}, "next": "@next"}])

pack("start", "station", name="ALREADY ON STATION",
     about="The flight has been holding over the town since dawn: no transit at all, but the BETA are already on their way and the tank isn't full any more.",
     threat=0, weight={"D": 3, "C": 3, "B": 2, "A": 1, "S": 1},
     entry={"mode": "ground"}, exit={"mode": "any", "at": "role:town.arrive"},
     intro="boot",
     facts=[{"en": "ON STATION", "ja": "現地待機中", "when": "brief"}],
     points={"start": "role:town.arrive", "start_heading": "role:town.c", "home": "role:start.pad"},
     prop_start=82.0,
     briefing=[{"line": "rf_b_station", "title": "ON STATION OVER {town_name}", "chip": 0, "cam": {"fit": ["role:town.arrive", "role:town.c"], "pad": 700},
                "do": [{"t": "mark", "at": "role:town.arrive", "kind": "base", "label": "TAKA FLIGHT - ON STATION", "keep": True}]}],
     beats=[
         {"id": "start_station", "objective": "ON STATION OVER {town_name}", "key": "WAIT FOR TAKA-1", "waypoint": "start_heading", "pilot": "wait", "lead": {"mode": "hold", "to": "start"},
          "cues": [[0.8, "say", "st_rf_cp_station"], ["+0.3", "say", "st_rf_01_launch"], ["+0.2", "park", False]],
          "until": {"cues": 0.3, "t": 30.0}, "next": "start_station_up"},
         {"id": "start_station_up", "objective": "UP - FORM ON TAKA-1", "key": "CTRL: NOE FLIGHT", "waypoint": "lead", "pilot": "follow",
          "lead": {"mode": "route", "to": "role:town.c", "speed": 50.0, "agl": 14.0},
          "cues": [[0.0, "park", False]], "until": {"airborne": True, "t": 20.0}, "next": "@next"}])

# ---------------------------------------------------------------- TOWN
# (by sea: the packs that go for the people in the streets down to the quay and on it, Minato's own: see the port pack)
# (REFUGEE v3, 2026-10-23: "BETA show up by the water in HUGE numbers making it impossible even on C": smaller, and
# every one of them overland from the town's inland ways in; the fifth (it came out of the bay at the ships) comes
# across the paddies from the west now)
SEA_PACKS = [150, 170, 180, 200, 150]  # (street 1, street 2, quay 1, quay 2, the west; measured: tools/sortie/refugee_report.py, docs/sortie_modules.md REFUGEE v3)
TOWNS = {
    "large": dict(name="THE BIG TOWN", civ=1800, threat=2, weight={"D": 1, "C": 3, "B": 3, "A": 3, "S": 3}, line="rf_b_town_large", civ_txt="~1,800",
                  about="The zone's biggest town still full of people: Nakamura (Kitayama) or Hamamachi behind the beach (the coast). Eighteen hundred civilians, a dozen convoys."),
    "small": dict(name="THE VILLAGE", civ=1000, threat=1, weight={"D": 3, "C": 3, "B": 2, "A": 1, "S": 1}, line="rf_b_town_small", civ_txt="~1,000",
                  about="A smaller place: Kamiyama behind a breaking line (Kitayama) or Nishihama by the delta (the coast). A thousand civilians."),
    "port": dict(name="THE PORT", civ=2400, threat=3, weight={"D": 1, "C": 2, "B": 3, "A": 3, "S": 3}, line="rf_b_town_port", civ_txt="~2,400",
                 about="Minato's port (the coast only; elsewhere the big town): two thousand four hundred people, and no road out: they go BY SEA, ship after ship from the quay (no buses: the Developer 2026-10-22, \"the refugee mission by the coast is nonsensical, there is a bus exporting people, but also the ship\"). The flight holds the streets down to the quay and the quay; the BETA come overland, along the headland and across the paddies (REFUGEE v3: never out of the bay behind the quay)."),
}
for vid, t in TOWNS.items():
    sea = vid == "port"  # (the port goes by sea: ship after ship from the quay, no convoys; scripts/evac.gd BY SEA)
    p = pack("town", vid, name=t["name"], about=t["about"], threat=t["threat"], weight=t["weight"], town=vid,
             entry={"mode": "any"}, exit={"mode": "any", "at": "role:town.hold"},
             facts=[{"en": "TOWN: {town_name}", "ja": "対象：{town_name_ja}", "when": "brief"},
                    {"en": "CIVILIANS: %s" % t["civ_txt"], "ja": "避難民：約%s名" % t["civ_txt"].strip("~").replace(",", ""), "when": "brief"}]
                   + ([{"en": "EVACUATION: BY SEA - SHIPS FROM THE QUAY", "ja": "避難：海路 - 岸壁から船で", "when": "brief"}] if sea else []),
             evac={"civilians": t["civ"], "mix": [] if sea else ["bus", "bus", "evac_truck"], "waiting0": 0.22, "duration": 470.0 if vid != "small" else 380.0},
             briefing=[{"line": t["line"], "title": "{town_name} - %s CIVILIANS%s" % (t["civ_txt"], " - BY SEA" if sea else ""), "chip": 1, "params": ["CIVILIANS"],
                        "cam": {"fit": ["role:town.c", "role:town.port.sail.0", "role:town.axes.main.near"] if sea else ["role:town.c", "role:town.exit", "role:town.axes.main.near"], "pad": 600},
                        "do": ([{"t": "mark", "at": "role:town.c", "kind": "cp", "label": "{town_name}: THE PEOPLE COME OUT", "keep": True},
                                {"t": "route", "id": "evac_quay", "pts": ["role:town.c", "role:town.muster"], "col": "cyan", "label": "DOWN TO THE QUAY", "label_at": 1, "secs": 1.5, "keep": True},
                                {"t": "mark", "at": "role:town.muster", "kind": "rally", "label": "THE QUAY - EVAC POINT", "keep": True},
                                {"t": "route", "id": "evac_sea", "pts": "role:town.port.sail", "col": "cyan", "dashed": True, "label": "THE SHIPS' WAY OUT", "label_at": 1, "secs": 2.0, "keep": True}] if sea else
                               [{"t": "mark", "at": "role:town.muster", "kind": "cp", "label": "{town_name}: EVACUATION", "keep": True},
                                {"t": "route", "id": "evac_road", "pts": "role:town.routes.main", "col": "cyan", "label": "THE ROAD OUT", "label_at": 2, "secs": 2.0, "keep": True},
                                {"t": "mark", "at": "role:town.exit", "kind": "rally", "label": "SAFE BEHIND THE LINE", "keep": True}])}],
             params=[["CIVILIANS", ("%s civilians walking down to the quay; ship after ship takes them off. No buses: the sea is the only way out. Every one counts" if sea else
                                    "%s civilians, the buses and army trucks loading in the square; every one counts") % t["civ_txt"]]],
             beats=[
                 {"id": "town_arrive", "objective": "ARRIVE OVER {town_name}", "key": "FOLLOW TAKA-1 - OVER THE TOWN", "waypoint": "lead", "pilot": "follow",
                  "start": "@prev_exit", "start_heading": "role:town.c",
                  "lead": {"mode": "route", "to": "role:town.hold", "via": ["role:town.c"], "speed": 60.0, "agl": 30.0},
                  "cues": [[0.0, "evac_start"], [0.2, "evac_cam", "muster", "EVAC CONTROL - {town_name}", "EVACUATION IN PROGRESS"], [0.5, "urgent", "st_rf_ev_hello"],
                           ["+0.3", "say", "st_rf_cp_town"], ["+0.3", "say", "st_rf_01_town"], ["+0.4", "say", "st_rf_03_crowd"], ["+0.3", "say", "st_rf_02_quiet"]],
                  "until": {"arrive": 260.0, "t": 90.0}, "next": "town_post"},
                 {"id": "town_post", "objective": "TAKE POSITION - {axis_main}", "key": "JUMP MODE - COVER THE WAY TO THE QUAY" if sea else "JUMP MODE - COVER THE TOWN'S EDGE", "waypoint": "role:town.hold", "marker": "near", "marker_r": 500.0, "marker_label": "{hold_label}", "pilot": "fight",
                  "start": "role:town.hold", "start_heading": "role:town.axes.main.near",
                  "lead": {"mode": "hold", "to": "role:town.hold", "give": {"to": "role:town.c", "standoff": 260.0}},
                  # (EV's "first group leaving" and the driver's "moving out" are said when the first convoy actually goes:
                  # scripts/evac.gd _depart. The second evac_alerts holds the beat to its old ~22 s before the waves)
                  "cues": [[0.5, "say", "st_rf_01_posts"], [0.5, "evac_alerts", True], [18.0, "evac_alerts", True]],
                  "until": {"cues": 4.0, "t": 40.0}, "next": "@next"}])
    if vid != "port":
        # (a road town: buses and trucks. A zone whose evacuations go by sea (the coast) rolls its port instead)
        p["needs"] = "evac_road"
        p["else"] = "port"
    if vid == "port":
        p["needs"] = "evac:port"
        p["else"] = "large"
        p["evac"]["port"] = "role:town.port"
        p["evac"]["by"] = "sea"
        p["evac"]["ships"] = 3  # (berths: ship after ship comes alongside them, scripts/evac.gd _sea_spawn)
        p["evac"]["ship_cap"] = 420
        # Minato's own knobs by grade, over the grade's (SortieGen.compile; scripts/evac.gd): its districts are
        # 450-650 m from the square on the quay, four or five minutes on foot through where the BETA come
        # ashore. waiting0: the share already at the square when the flight arrives (the rest walk in, and
        # can be fought for); release_k: the share of the evacuation's length the town empties over;
        # walk_k: the crowds' pace. B: they've been moving a while and they hurry; A: caught late; S: caught
        # in their homes, the first convoys go near empty and nearly everyone has to be got through the streets.
        # REFUGEE v3 (measured 2026-10-23, the test pilot kept alive, 4 seeds a grade): with the faster people, the lulls
        # and the packs overland, Minato went C 100 / B 80 / A 71 / S 44 % saved (before: ~79 / 31 / 14 / 6); board_k (the
        # gangways' pace x) and the walk bring it back toward the Developer's B ~40-50 %, A ~20-30 %, S very low.
        p["evac"]["grade_knobs"] = {
            "C": {"board_k": 0.9},
            "B": {"waiting0": 0.2, "release_k": 0.6, "walk_k": 1.0, "board_k": 0.7},
            "A": {"waiting0": 0.12, "release_k": 0.66, "walk_k": 0.95, "board_k": 0.55},
            "S": {"waiting0": 0.06, "release_k": 0.72, "walk_k": 0.9, "board_k": 0.45},
        }
        # BY SEA, as hard as by road (the Developer: hard, punishing, never easier). By road the convoys died on a
        # 4.7 km road past the herds; by sea nobody's on a road: the people are only ever in the streets down to
        # the quay and on it. So the BETA go for them there: packs that slip past the flight's posts into the
        # streets (role:town.strike: the way down to the quay) while the crowds are walking, and onto the quay
        # itself (role:town.muster) while it's full, the counts by the grade's BETA knob as every wave's.
        p["formations"] = [
            # (REFUGEE v3: overland, from the town's inland ways in, never out of the bay behind the quay: the headland's
            # and the paddies' far points, past the armour on the outskirts, into the streets)
            wave("q_street1", "main", SEA_PACKS[0], {"tank": 0.55, "warrior": 0.35, "grappler": 0.1}, 140.0, 90.0, at="role:town.axes.main.fire"),
            wave("q_street2", "flank", SEA_PACKS[1], {"tank": 0.55, "warrior": 0.35, "grappler": 0.1}, 150.0, 100.0, at="role:town.axes.flank.fire"),
            wave("q_quay1", "flank", SEA_PACKS[2], {"tank": 0.5, "warrior": 0.35, "grappler": 0.15}, 140.0, 90.0, at="role:town.axes.flank.near"),
            wave("q_quay2", "main", SEA_PACKS[3], {"tank": 0.5, "warrior": 0.35, "grappler": 0.15}, 150.0, 100.0, at="role:town.axes.main.near"),
            wave("q_bay", "flank", SEA_PACKS[4], {"tank": 0.6, "warrior": 0.3, "grappler": 0.1}, 160.0, 90.0, at="role:town.axes.flank.from")]
        p["merge"] = {"hold": [[12.0, "wake", "q_street1"], [12.0, "advance", "q_street1", "role:town.strike.0", 18.0, 1200.0],
                               [60.0, "wake", "q_street2"], [60.0, "advance", "q_street2", "role:town.strike.1", 18.0, 1300.0]],
                      "hold2": [[15.0, "wake", "q_quay1"], [15.0, "advance", "q_quay1", "role:town.muster", 19.0, 1200.0],
                                [70.0, "wake", "q_quay2"], [70.0, "advance", "q_quay2", "role:town.muster", 19.0, 1300.0],
                                [40.0, "wake", "q_bay"], [40.0, "advance", "q_bay", "role:town.muster", 16.0, 1300.0]]}
    # REFUGEE v3's events (scripts/evac_pressure.gd wakes them when the roll has them, asleep till then): the LASER
    # WINDOW's group on the high ground, the SMALL DESTROYER PACK out on the flank (2-4 by the grade's ev_dd knob).
    p["formations"] = p.get("formations", []) + [
        {"group": "ev_lz", "at": "role:town.high", "rx": 120.0, "rz": 100.0, "count": 30, "lasers": 4, "laser_spread": 50.0, "asleep": True, "drift": 0.0,
         "mix": {"tank": 0.6, "warrior": 0.4}},
        {"group": "ev_dd", "at": "role:town.axes.flank.fire", "rx": 60.0, "rz": 40.0, "count": 3, "asleep": True, "drift": 0.0, "mix": {"destroyer": 1.0}}]

# ---------------------------------------------------------------- THREAT
def hold_beats(vid, early, late, stream, briefed_sea=False):
    """Two hold beats: the first waves, then the tide (the stream runs on through the complication and the exit)."""
    b1 = {"id": "threat_%s_1" % vid, "objective": "{hold_obj}", "key": "{evac_watch}", "waypoint": "role:town.hold", "marker": "near", "marker_r": 700.0, "marker_label": "{hold_label}", "pilot": "fight",
          "start": "role:town.hold", "start_heading": "role:town.axes.main.near", "merge": "hold",
          "lead": {"mode": "hold", "to": "role:town.hold", "give": {"to": "role:town.c", "standoff": 260.0}},
          "cues": [[0.0, "music"] + MUSIC_HOLD, [0.0, "callouts", "role:town.c", 1500.0, CALLOUTS]] + early,
          "until": {"evac_released": 0.4, "t": 230.0}, "next": "threat_%s_2" % vid}
    b2 = {"id": "threat_%s_2" % vid, "objective": "{hold2_obj}", "key": "{evac_guard}", "waypoint": "evac_hot", "marker": "near", "marker_r": 600.0, "marker_label": "BREAKING IN", "pilot": "fight",
          "start": "role:town.hold", "start_heading": "role:town.axes.main.near", "merge": "hold2",
          "lead": {"mode": "hold", "to": "role:town.hold", "give": {"to": "role:town.c", "standoff": 260.0}},
          "cues": late + [[1.0, "stream"] + stream],
          "until": {"evac_released": 0.62, "t": 200.0}, "next": "@next"}
    return [b1, b2]


# (the Developer 2026-10-21: "boring with nothing happening": the first wave took 30-70 s to reach the flight. Now
# fast probes of the main wave's screen are on them in ~15 s and ~50 s (tools/sortie/pace_audit.py), and at 65 s a pack leaks
# round the flank into the streets for the square: the sector watch calls it, the flight goes to it, evac.gd "square")
PROBE = [[0.0, "wake", "w_probe"], [0.0, "advance", "w_probe", "role:town.axes.main.to", 24.0, 1300.0],
         [25.0, "wake", "w_probe2"], [25.0, "advance", "w_probe2", "role:town.axes.main.to", 24.0, 1000.0]]
LEAK = [[65.0, "wake", "w_leak"], [65.0, "advance", "w_leak", "role:town.muster", 19.0, 1200.0]]
PROBE_WAVES = [wave("w_probe", "main", 45, {"tank": 0.55, "warrior": 0.45}, 140.0, 90.0), wave("w_probe2", "main", 30, {"tank": 0.6, "warrior": 0.4}, 120.0, 80.0), wave("w_leak", "flank", 40, {"tank": 0.6, "warrior": 0.3, "grappler": 0.1}, 140.0, 90.0)]
# (the cues run in their listed order: PROBE first, at 0 s; LEAK after the 50 s ones)
ONE_BASE = PROBE + [[0.0, "wake", "w_main1"], [0.0, "advance", "w_main1", "role:town.axes.main.to", 16.0, 2100.0], [0.4, "urgent", "st_rf_cp_contact"], ["+0.3", "say", "st_rf_01_weapons"],
             [50.0, "wake", "w_main2"], [50.0, "advance", "w_main2", "role:town.axes.main.to", 17.0, 2400.0]]
ONE_EARLY = ONE_BASE + LEAK
# (a Destroyer-class charge for the road out's first stretch; by sea, the way down to the quay: role:town.strike)
CHARGE = [[24.0, "wake", "charge"], [24.0, "advance", "charge", "role:town.strike.1", 30.0, 1900.0], [25.0, "spot_road"]]
pack("threat", "one", name="ONE AXIS",
     about="The herd comes down one way at the town: wave after wave, then the tide, and a Destroyer-class charge for the road.",
     threat=1, weight={"D": 4, "C": 3, "B": 2, "A": 1, "S": 1},
     entry={"mode": "any"}, exit={"mode": "any", "at": "role:town.hold"},
     facts=[{"en": "THREAT: {axis_main}", "ja": "脅威：{axis_main_ja}", "when": "brief"}],
     formations=[wave("w_main1", "main", 230), wave("w_main2", "main", 260), wave("w_main3", "main", 280), wave("charge", "main", 40, MIX_CHARGE, 220.0, 120.0)] + PROBE_WAVES,
     briefing=[{"line": "rf_b_one", "title": "THE THREAT - {axis_main}", "chip": 2, "params": ["BETA"], "cam": {"fit": ["role:town.c", "role:town.axes.main.fire"], "pad": 900},
                "do": [{"t": "beta", "id": "wm", "at": "role:town.axes.main.fire", "rx": 300, "rz": 200, "to": "role:town.axes.main.to", "label": "{axis_main}", "delay": 0.5, "secs": 2.0}]}],
     params=[["BETA", "Waves of ~300 down one axis, then a tide that won't stop; Destroyer-class charges go for the road"]],
     beats=hold_beats("one", ONE_EARLY, [[0.0, "wake", "w_main3"], [0.0, "advance", "w_main3", "role:town.axes.main.to", 17.0, 2000.0], [0.3, "urgent", "st_rf_ev_more"]] + CHARGE,
                      [["w_main1", "w_main2", "w_main3"], "role:town.axes.main.to", 40.0, 17.0, 2000.0, {"low": 50, "r": 900.0, "gap": 25.0}]))

# (the flank wakes with the main's second wave, at 50 s: it was written 35 s but listed after the 50 s cues, so it
# always fired at 50, which is how it was balanced)
TWO_EARLY = ONE_BASE + [[50.0, "wake", "w_flank1"], [50.0, "advance", "w_flank1", "role:town.axes.flank.to", 16.0, 2000.0], [50.0, "urgent", "st_rf_ev_flank"], ["+0.3", "say", "st_rf_01_split"]] + LEAK
pack("threat", "two", name="TWO AXES",
     about="Two herds converge on the town from two sides: the flight can't be everywhere, and the army (if any) is spread thin.",
     threat=3, weight={"D": 1, "C": 2, "B": 3, "A": 3, "S": 3},
     entry={"mode": "any"}, exit={"mode": "any", "at": "role:town.hold"},
     facts=[{"en": "THREAT: {axis_main} AND {axis_flank}", "ja": "脅威：{axis_main_ja}・{axis_flank_ja}", "when": "brief"}],
     formations=[wave("w_main1", "main", 210), wave("w_main2", "main", 240), wave("w_main3", "main", 260), wave("w_flank1", "flank", 200), wave("w_flank2", "flank", 230),
                 wave("charge", "main", 44, MIX_CHARGE, 220.0, 120.0)] + PROBE_WAVES,
     briefing=[{"line": "rf_b_two", "title": "THE THREAT - TWO AXES", "chip": 2, "params": ["BETA"], "cam": {"fit": ["role:town.c", "role:town.axes.main.fire", "role:town.axes.flank.fire"], "pad": 900},
                "do": [{"t": "beta", "id": "wm", "at": "role:town.axes.main.fire", "rx": 300, "rz": 200, "to": "role:town.axes.main.to", "label": "{axis_main}", "delay": 0.5, "secs": 2.0},
                       {"t": "beta", "id": "wf", "at": "role:town.axes.flank.fire", "rx": 260, "rz": 180, "to": "role:town.axes.flank.to", "label": "{axis_flank}", "delay": 1.5, "secs": 2.0}]}],
     params=[["BETA", "Two axes: waves of ~250 from each, then the tide from both; Destroyer-class charges go for the road"]],
     beats=hold_beats("two", TWO_EARLY, [[0.0, "wake", "w_main3"], [0.0, "advance", "w_main3", "role:town.axes.main.to", 17.0, 2000.0], [8.0, "wake", "w_flank2"], [8.0, "advance", "w_flank2", "role:town.strike.0", 17.0, 2100.0],
                                         [0.3, "urgent", "st_rf_ev_more"]] + CHARGE,
                      [["w_main1", "w_main2", "w_main3", "w_flank1", "w_flank2"], "role:town.c", 35.0, 17.0, 2000.0, {"low": 60, "r": 1000.0, "gap": 22.0}]))

SEA_LATE = [[0.0, "wake", "w_main3"], [0.0, "advance", "w_main3", "role:town.axes.main.to", 17.0, 2000.0],
            [6.0, "wake", "w_sea1"], [6.0, "advance", "w_sea1", "role:town.axes.sea.to", 15.0], [6.5, "reveal", "SONAR: A WAVE COMING OUT OF THE SEA"],
            [6.5, "urgent", "st_rf_cp_sea"], ["+0.3", "say", "st_rf_03_sea"], [50.0, "wake", "w_sea2"], [50.0, "advance", "w_sea2", "role:town.axes.sea.to", 16.0]] + CHARGE
pack("threat", "sea", name="ONE AXIS + FROM THE SEA",
     about="Briefed as one axis inland; halfway through, sonar picks up a wave walking in along the seabed: it comes out of the surf behind the town (a town on the sea evacuated by road only; never where the ships load at the quay behind it, the coast by sea: two axes there, the Developer 2026-10-23 #7).",
     threat=3, weight={"D": 1, "C": 2, "B": 3, "A": 3, "S": 3}, needs="town:axes.sea&evac_road", **{"else": "two"},
     entry={"mode": "any"}, exit={"mode": "any", "at": "role:town.hold"},
     facts=[{"en": "THREAT: {axis_main}", "ja": "脅威：{axis_main_ja}", "when": "brief"},
            {"en": "SONAR: A WAVE COMING OUT OF THE SEA", "ja": "ソナー：海中から上陸群", "when": "beat:threat_sea_2"}],
     formations=[wave("w_main1", "main", 230), wave("w_main2", "main", 260), wave("w_main3", "main", 260),
                 wave("w_sea1", "sea", 250, None, 320.0, 200.0), wave("w_sea2", "sea", 270, None, 320.0, 200.0), wave("charge", "main", 44, MIX_CHARGE, 220.0, 120.0)] + PROBE_WAVES,
     briefing=[{"line": "rf_b_one", "title": "THE THREAT - {axis_main}", "chip": 2, "params": ["BETA"], "cam": {"fit": ["role:town.c", "role:town.axes.main.fire"], "pad": 900},
                "do": [{"t": "beta", "id": "wm", "at": "role:town.axes.main.fire", "rx": 300, "rz": 200, "to": "role:town.axes.main.to", "label": "{axis_main}", "delay": 0.5, "secs": 2.0}]}],
     params=[["BETA", "Waves of ~300 down one axis, then a tide that won't stop; Destroyer-class charges go for the road"]],
     beats=hold_beats("sea", ONE_EARLY, SEA_LATE,
                      [["w_main1", "w_main2", "w_main3", "w_sea1", "w_sea2"], "role:town.c", 35.0, 17.0, 2000.0, {"low": 60, "r": 1000.0, "gap": 22.0}]))

# ---------------------------------------------------------------- SUPPORT (no beats: merged cues)
ARMY = [{"name": "army_1", "type": "mbt", "count": 3, "at": "role:town.army.0.at", "face": "role:town.army.0.face", "spacing": 40.0, "orders": "hold"},
        {"name": "army_2", "type": "ifv", "count": 2, "at": "role:town.army.1.at", "face": "role:town.army.1.face", "spacing": 36.0, "orders": "hold"},
        {"name": "army_3", "type": "mbt", "count": 1, "at": "role:town.army.1.at", "face": "role:town.army.1.face", "offset": [0.0, 45.0], "orders": "hold"}]
GUNS = [{"name": "battery", "type": "spg", "count": 6, "at": "role:battery.guns", "face": 0.0, "spacing": 45.0, "orders": "silent"}]
ARMY_HOLD = [[3.0, "say", "st_rf_ao_hello"], [70.0, "say", "st_rf_ao_contact"]]
ARMY_HOLD2 = [[30.0, "say", "st_rf_ao_heavy"]]
# An observed fire mission (StorySortie._barrage "keep", the Developer 2026-10-23 #5 "artillery? in the town?"): the guns
# lay on the BETA mass really on the approach, never within keep_r m of the town; none out there (they're in the
# streets): the battery checks fire and the FD says nothing. The FD's shot / splash calls go with the guns.
FD = {"keep": "role:town.c", "keep_r": 700.0, "adjust": 1500.0, "shot": "st_rf_fd_shot", "splash": "st_rf_fd_splash", "splash_s": 7.0}
GUN_HOLD = [[62.0, "barrage", "battery", "role:town.axes.main.fire", 420.0, 45.0, FD]]
GUN_HOLD2 = [[36.0, "barrage", "battery", "role:town.axes.main.fire", 420.0, 40.0, FD]]
SUPPORT = {
    "both": dict(name="ARMY AND GUNS", threat=0, weight={"D": 4, "C": 3, "B": 2, "A": 1, "S": 0}, allies=ARMY + GUNS, hold=ARMY_HOLD + GUN_HOLD, hold2=ARMY_HOLD2 + GUN_HOLD2,
                 line="rf_b_both", facts=[{"en": "SUPPORT: ARMY + ARTILLERY", "ja": "支援：陸軍・砲兵", "when": "brief"}],
                 about="An armoured company holds the outskirts (tanks, IFVs) and a battery behind the line answers fire missions.",
                 param="An armoured company on the outskirts; a 155 mm battery on call"),
    "army": dict(name="ARMY ON THE OUTSKIRTS", threat=1, weight={"D": 3, "C": 3, "B": 3, "A": 2, "S": 1}, allies=ARMY, hold=ARMY_HOLD, hold2=ARMY_HOLD2,
                 line="rf_b_army", facts=[{"en": "SUPPORT: ARMY ON THE OUTSKIRTS", "ja": "支援：陸軍部隊", "when": "brief"}],
                 about="An armoured company holds the outskirts; no guns: the battery's gone south.", param="An armoured company on the outskirts; no artillery"),
    "guns": dict(name="GUNS ONLY", threat=2, weight={"D": 2, "C": 2, "B": 3, "A": 3, "S": 2}, allies=GUNS, hold=GUN_HOLD, hold2=GUN_HOLD2,
                 line="rf_b_guns", facts=[{"en": "SUPPORT: ARTILLERY ONLY", "ja": "支援：砲兵のみ", "when": "brief"}],
                 about="Nobody on the ground but you; a battery behind the line answers fire missions.", param="No troops in the town; a 155 mm battery on call"),
    "none": dict(name="NOTHING", threat=3, weight={"D": 0, "C": 1, "B": 2, "A": 3, "S": 4}, allies=[], hold=[[3.0, "say", "st_rf_cp_alone"]], hold2=[],
                 line="rf_b_none", facts=[{"en": "SUPPORT: NONE", "ja": "支援：なし", "when": "brief"}],
                 about="Nothing. The army's gone, the guns are gone: four TSF and a town.", param="None. You're all they've got"),
}
# REFUGEE v3 (the Developer 2026-10-23: "there isn't enough military presence"): wherever the army's still here (every
# support but NOTHING) a checkpoint at the lot (an IFV and its infantry, two jeeps: the military police keeping the
# crowds moving) and a strongpoint dug in on the main way in (a bunker, two HMG nests, wire, its section); with the
# armour, one on the flank's way in too.
CHECKPOINT = [{"name": "checkpoint", "type": "ifv", "count": 1, "at": "role:town.lot", "face": 0.0, "offset": [0.0, -40.0], "orders": "hold"},
              {"name": "checkpoint_mp", "type": "jeep", "count": 2, "at": "role:town.lot", "face": 0.0, "offset": [30.0, -30.0], "spacing": 14.0, "orders": "hold"}]
# (ARMY: the main way in only - with one on each, Minato B with the armour and one axis lost nobody)
POSTS = {"both": ["main", "flank"], "army": ["main"], "guns": ["main"], "none": []}
for vid, sp in SUPPORT.items():
    dfs = {"positions": [{"prefab": "strongpoint", "at": "role:town.axes.%s.post" % ax, "front": "role:town.axes.%s.front" % ax} for ax in POSTS[vid]]}
    pack("support", vid, name=sp["name"], about=sp["about"], threat=sp["threat"], weight=sp["weight"],
         entry={"mode": "any"}, exit={"mode": "any"}, facts=sp["facts"], allies=sp["allies"] + (CHECKPOINT if vid != "none" else []),
         defences=dfs if POSTS[vid] else {},
         merge={"hold": sp["hold"], "hold2": sp["hold2"]},
         params=[["SUPPORT", sp["param"]]],
         briefing=[{"line": sp["line"], "title": "SUPPORT - %s" % sp["name"], "chip": 3, "params": ["SUPPORT"], "cam": {"fit": ["role:town.c", "role:town.army.0.at", "role:town.army.1.at"], "pad": 800},
                    "do": ([{"t": "mark", "at": "role:town.army.0.at", "kind": "x", "label": "ARMOUR", "keep": True}, {"t": "mark", "at": "role:town.army.1.at", "kind": "x", "label": "ARMOUR", "keep": True}] if "army" in vid or vid == "both" else [])
                    + ([{"t": "note", "id": "n_guns", "at": "role:town.axes.main.fire", "text": "155 MM ON CALL", "dx": 100, "dy": 40, "col": "amber", "delay": 0.8}] if vid in ("guns", "both") else [])}])

# ---------------------------------------------------------------- COMPLICATION (surprises: never briefed)
pack("comp", "none", name="NO COMPLICATION",
     about="Nothing extra goes wrong (as if that helps).", threat=0, weight={"D": 3, "C": 2, "B": 1, "A": 1, "S": 0},
     entry={"mode": "any"}, exit={"mode": "any", "at": "role:town.hold"},
     beats=[{"id": "comp_none", "objective": "{hold_obj}", "key": "RELOAD WHILE YOU CAN", "waypoint": "evac_hot", "marker": "near", "marker_r": 600.0, "marker_label": "{hold_label}", "pilot": "fight",
             "start": "role:town.hold", "start_heading": "role:town.axes.main.near", "lead": {"mode": "hold", "to": "role:town.hold", "give": {"to": "role:town.c", "standoff": 260.0}},
             # ("it's gone quiet" only if it has: nothing awake within 1.2 km of the town; the tide streams on through this beat)
             "cues": [[2.0, "evac_calm", "st_rf_03_lull", 1200.0], ["+0.3", "say", "st_rf_01_reload"]],
             "until": {"evac_released": 0.78, "t": 70.0}, "next": "@next"}])
pack("comp", "breakdown", name="A CONVOY BREAKS DOWN",
     about="A convoy's lead bus dies on the road out with a full load behind it; the crews need time to get it moving, and a pack has seen them. (By road only; by sea: the trapped street.)",
     threat=2, weight={"all": 2}, needs="evac_road", **{"else": "trapped"},
     entry={"mode": "any"}, exit={"mode": "any", "at": "role:town.breakdown"},
     facts=[{"en": "A CONVOY BROKEN DOWN ON THE ROAD", "ja": "車列が路上で故障", "when": "beat:comp_bd"}],
     formations=[wave("bd_pack", "flank", 150, {"tank": 0.7, "warrior": 0.3}, 220.0, 160.0)],
     beats=[{"id": "comp_bd", "objective": "A CONVOY'S IN TROUBLE - GUARD IT", "key": "THEY NEED TIME TO FIX IT - KEEP THE BETA OFF", "waypoint": "evac_breakdown", "marker": "near", "marker_r": 300.0, "marker_label": "CONVOY", "pilot": "fight",
             "start": "role:town.breakdown", "start_heading": "role:town.axes.flank.near", "lead": {"mode": "fight", "to": "role:town.breakdown", "speed": 40.0},
             # (the driver, evacuation control and the SL call the breakdown when the bus actually dies on the road:
             # scripts/evac.gd _breakdown_tick. The pack wakes at 26 s, where it did behind those lines before)
             "cues": [[0.0, "evac_breakdown"], [26.0, "wake", "bd_pack"], [26.0, "advance", "bd_pack", "role:town.breakdown", 18.0, 1500.0]],
             "until": {"breakdown_done": True, "t": 170.0}, "next": "comp_bd_go"},
            {"id": "comp_bd_go", "objective": "THEY'RE MOVING AGAIN", "key": "BACK TO THE TOWN", "waypoint": "role:town.hold", "pilot": "fight",
             "start": "role:town.breakdown", "start_heading": "role:town.hold", "lead": {"mode": "fight", "to": "role:town.hold", "speed": 40.0},
             "cues": [[0.3, "evac_verdict_bd"]], "until": {"cues": 1.0, "t": 15.0}, "next": "@next"}])
pack("comp", "bridge", name="THE BRIDGE GOES",
     about="A Destroyer-class charge takes the road bridge out: every convoy after it has to take the long detour across the fields, in the open. (By road only; by sea: the Grappler-class in the streets, harder, never easier.)",
     threat=2, weight={"all": 2}, needs="evac_road", **{"else": "grapplers"},
     entry={"mode": "any"}, exit={"mode": "any", "at": "role:town.routes.alt.2"},
     # (revealed as the charge starts: the bridge itself goes when it gets there, scripts/evac.gd _bridge_tick)
     facts=[{"en": "DESTROYER-CLASS CHARGE ON THE BRIDGE", "ja": "突撃級、橋梁へ突進", "when": "beat:comp_br"}],
     formations=[wave("br_charge", "flank", 14, {"destroyer": 0.8, "tank": 0.2}, 120.0, 80.0), wave("br_pack", "flank", 170, {"tank": 0.65, "warrior": 0.3, "grappler": 0.05}, 240.0, 160.0)],
     # (the objective and key change to "THE BRIDGE IS DOWN - COVER THE DETOUR" when it goes: scripts/evac.gd _bridge)
     beats=[{"id": "comp_br", "objective": "DESTROYER-CLASS ON THE BRIDGE - COVER THE CONVOYS", "key": "THE CONVOYS MAY HAVE TO TAKE THE FIELD ROAD", "waypoint": "role:town.routes.alt.2", "marker": "near", "marker_r": 500.0, "marker_label": "DETOUR", "pilot": "fight",
             "start": "role:town.hold", "start_heading": "role:town.routes.alt.2", "lead": {"mode": "fight", "to": "role:town.routes.alt.2", "speed": 45.0},
             # (the bridge goes when the charge gets there, at 40 s at most: scripts/evac.gd _bridge_tick, which says
             # evacuation control's "the bridge is down!" and the SL's detour call then; it used to go 9 s after the
             # charge woke, ~800 m short of the bridge)
             "cues": [[0.0, "wake", "br_charge"], [0.0, "advance", "br_charge", "role:town.bridge", 34.0, 1100.0], [0.5, "urgent", "st_rf_02_bridge"],
                      [9.0, "evac_bridge", "br_charge", 40.0],
                      # (21 s: where the pack woke before, behind those two lines)
                      [21.0, "wake", "br_pack"], [21.0, "advance", "br_pack", "role:town.routes.alt.2", 18.0, 1500.0]],
             "until": {"evac_released": 0.8, "t": 130.0}, "next": "@next"}])
pack("comp", "lasers", name="LASER-CLASS ON THE HIGH GROUND",
     about="A Laser-class group walks up onto the high ground over the town: the sky over the streets closes, and the convoys' air cover with it. Kill them, low, through the buildings.",
     threat=3, weight={"D": 0, "C": 1, "B": 2, "A": 3, "S": 3},
     entry={"mode": "any"}, exit={"mode": "any", "at": "role:town.hold"},
     facts=[{"en": "LASER-CLASS ON THE HIGH GROUND", "ja": "高地にレーザー級", "when": "beat:comp_lz"}],
     formations=[{"group": "comp_lz", "at": "role:town.high", "rx": 140.0, "rz": 120.0, "count": 90, "lasers": 5, "laser_spread": 60.0, "asleep": True, "drift": 0.0, "mix": {"tank": 0.6, "warrior": 0.4}}],
     beats=[{"id": "comp_lz", "objective": "LASER-CLASS ON THE HIGH GROUND - KILL THEM", "key": "STAY LOW - USE THE GROUND AND THE BUILDINGS", "waypoint": "group:comp_lz", "marker": "route", "pilot": "fight",
             # (the lead takes the flight at them, low, as the SL's "close in!" and the marker say: it used to stay on the
             # town's hold point ~3 km off while the marker sat on the Laser-class and the SL called the flight in)
             "start": "role:town.hold", "start_heading": "role:town.high", "lead": {"mode": "fight", "to": "role:town.high", "speed": 30.0},
             "cues": [[0.0, "wake", "comp_lz"], [0.3, "urgent", "st_rf_cp_lasers"], ["+0.3", "say", "st_rf_01_lasers"], [14.0, "say", "st_rf_03_pinned"]],
             "until": {"lasers_dead": "comp_lz", "t": 240.0}, "next": "comp_lz_done"},
            {"id": "comp_lz_done", "objective": "BACK TO THE TOWN", "key": "", "waypoint": "role:town.hold", "pilot": "fight",
             "start": "role:town.high", "start_heading": "role:town.hold", "lead": {"mode": "fight", "to": "role:town.hold", "speed": 40.0},
             "cues": [[0.3, "say", "st_rf_01_lasers_done"]], "until": {"cues": 1.0, "t": 15.0}, "next": "@next"}])
pack("comp", "trapped", name="CIVILIANS TRAPPED",
     about="A street of people cut off by a pack between them and the square: they won't move till the street's clear.",
     threat=2, weight={"all": 2},
     entry={"mode": "any"}, exit={"mode": "any", "at": "role:town.trapped"},
     facts=[{"en": "CIVILIANS TRAPPED IN A STREET", "ja": "市街地に避難民が孤立", "when": "beat:comp_tr"}],
     formations=[wave("tr_pack", "main", 110, {"tank": 0.55, "warrior": 0.4, "grappler": 0.05}, 160.0, 120.0)],
     beats=[{"id": "comp_tr", "objective": "CIVILIANS TRAPPED - CLEAR THEIR STREET", "key": "{trapped_key}", "waypoint": "role:town.trapped", "marker": "near", "marker_r": 200.0, "marker_label": "TRAPPED", "pilot": "fight",
             "start": "role:town.hold", "start_heading": "role:town.trapped", "lead": {"mode": "fight", "to": "role:town.trapped", "speed": 35.0},
             "cues": [[0.0, "evac_trapped"], [0.3, "urgent", "st_rf_ev_trapped"], ["+0.3", "say", "st_rf_01_trapped"],
                      [1.0, "wake", "tr_pack"], [1.0, "advance", "tr_pack", "role:town.trapped", 15.0, 900.0]],
             "until": {"trapped_done": True, "t": 170.0}, "next": "comp_tr_out"},
            {"id": "comp_tr_out", "objective": "BACK TO THE TOWN", "key": "", "waypoint": "role:town.hold", "pilot": "fight",
             "start": "role:town.trapped", "start_heading": "role:town.hold", "lead": {"mode": "fight", "to": "role:town.hold", "speed": 35.0},
             "cues": [[0.3, "evac_verdict_tr"]], "until": {"cues": 1.0, "t": 15.0}, "next": "@next"}])
pack("comp", "grapplers", name="A GRAPPLER PACK IN THE STREETS",
     about="A Grappler-class pack gets in among the houses and goes for the square: close quarters among the buildings.",
     threat=3, weight={"D": 0, "C": 1, "B": 2, "A": 3, "S": 3},
     entry={"mode": "any"}, exit={"mode": "any", "at": "role:town.muster"},
     facts=[{"en": "GRAPPLER-CLASS IN THE STREETS", "ja": "要撃級、市街地に侵入", "when": "beat:comp_gr"}],
     formations=[wave("comp_gr", "flank", 22, {"grappler": 0.7, "tank": 0.3}, 120.0, 90.0)],
     beats=[{"id": "comp_gr", "objective": "GRAPPLER-CLASS IN THE STREETS - STOP THEM", "key": "CLOSE QUARTERS - WATCH FOR THE REAR-UP", "waypoint": "group:comp_gr", "marker": "route", "pilot": "fight",
             "start": "role:town.hold", "start_heading": "role:town.muster", "lead": {"mode": "fight", "to": "role:town.muster", "speed": 35.0},
             "cues": [[0.0, "wake", "comp_gr"], [0.0, "advance", "comp_gr", "role:town.muster", 13.0, 800.0], [0.3, "urgent", "st_rf_ev_grapplers"], ["+0.3", "say", "st_rf_01_grapplers"]],
             "until": {"cleared": ["comp_gr", 0.2], "t": 170.0}, "next": "@next"}])

# ---------------------------------------------------------------- EXIT (the climax)
pack("exit", "last", name="ESCORT THE LAST CONVOY",
     about="Everyone left piles onto the last convoy; the flight takes it out down the road with the herd on its heels. (By road only; by sea: the last ships.)",
     threat=2, weight={"all": 3}, needs="evac_road", **{"else": "ships"},
     entry={"mode": "any"}, exit={"mode": "any", "at": "role:town.exit"},
     facts=[{"en": "EXIT: ESCORT THE LAST CONVOY", "ja": "撤収：最終車列を護衛", "when": "brief"}],
     formations=[wave("last_charge", "main", 40, MIX_CHARGE, 200.0, 110.0),
                 # (the boarding's scare: a pack out of the flank for the buses in the lot, 12 s into the last call)
                 wave("last_lot", "flank", 35, {"tank": 0.5, "warrior": 0.35, "grappler": 0.15}, 120.0, 80.0),
                 # (scripts/evac.gd's escort: out of the fields onto the road ahead of the last convoy, a third of the way out)
                 wave("last_ambush", "flank", 70, {"tank": 0.6, "warrior": 0.32, "grappler": 0.08}, 120.0, 80.0)],
     briefing=[{"line": "rf_b_last", "title": "THE LAST CONVOY", "chip": 4, "cam": {"fit": ["role:town.c", "role:town.exit"], "pad": 700},
                "do": [{"t": "route", "id": "last", "pts": "role:town.routes.main", "col": "amber", "flight": 4, "label": "ESCORT IT OUT", "label_at": 2, "secs": 2.0}]}],
     # (the Developer 2026-10-21, report #17: "it's not clear what's happening, the loading phase takes too long". The
     # marker's on the buses in the lot, the objective's note counts it (BOARDING: n AT THE BUSES - m STILL COMING -
     # ROLLS IN 0:ss, scripts/evac.gd board_left), evacuation control and the driver call it, and at most LAST_MAX
     # (40 s) of it: whoever's still walking in when it goes is left behind. A pack goes for the lot 12 s in.)
     beats=[{"id": "exit_last_call", "objective": "THE LAST CONVOY - HOLD THE LOT WHILE THEY BOARD", "key": "EVERYONE LEFT IS GETTING ON - KEEP THE BETA OFF THE BUSES", "waypoint": "role:town.lot", "marker": "near", "marker_r": 250.0, "marker_label": "LAST CONVOY - BOARDING", "pilot": "fight",
             "start": "role:town.hold", "start_heading": "role:town.lot", "lead": {"mode": "fight", "to": "role:town.lot", "speed": 35.0},
             "cues": [[0.0, "evac_last"], [0.0, "music"] + MUSIC_CLIMAX, [0.3, "urgent", "st_rf_ev_last"], ["+0.3", "say", "st_rf_cp_last"], ["+0.3", "say", "st_rf_01_last"],
                      [12.0, "wake", "last_lot"], [12.0, "advance", "last_lot", "role:town.lot", 20.0, 650.0], [13.0, "evac_boarding_say", "st_rf_ev_lot", True]],
             # (t: past evac.gd's own cap on the wait, LAST_CAP 60 s when nobody's at the lot yet and people are still coming:
             # the beat ends when the convoy rolls, not before with the driver calling "moving out" from a parked bus)
             "until": {"convoy_rolling": True, "t": 80.0}, "next": "exit_last_run"},
            {"id": "exit_last_run", "objective": "ESCORT THE LAST CONVOY OUT", "key": "STAY WITH IT - KILL WHAT GOES FOR IT", "waypoint": "evac_last", "marker": "near", "marker_r": 250.0, "marker_label": "LAST CONVOY", "pilot": "fight",
             "start": "role:town.lot", "start_heading": "role:town.exit", "lead": {"mode": "fight", "to": "role:town.exit", "speed": 30.0},
             "cues": [[0.0, "evac_follow", True], [0.0, "stream", ["w_main1", "w_main2", "w_main3"], "flight", 28.0, 22.0, 1500.0], [1.0, "urgent", "st_rf_dr_last"], ["+0.3", "say", "st_rf_01_escort"],
                      [0.0, "music_swell", 3.0, 8.0], [22.0, "wake", "last_charge"], [22.0, "advance", "last_charge", "role:town.breakdown", 33.0, 1500.0], [22.5, "spot_road"]],
             "until": {"convoy_out": True, "t": 320.0}, "next": "exit_last_end"},
            {"id": "exit_last_end", "objective": "THE LAST CONVOY", "key": "", "waypoint": "role:town.exit", "pilot": "follow",
             "start": "role:town.exit", "start_heading": "role:town.exit", "lead": {"mode": "hold", "to": "role:town.exit"},
             "cues": [[0.0, "evac_follow", False], [0.0, "stream", "off"], [0.0, "evac_close"], [0.0, "hunt_done"], [0.0, "mark_end", "L"], [0.3, "evac_verdict_last"], [3.0, "music_out", 8.0]],
             "until": {"cues": 1.5, "t": 25.0}, "next": "@next"}])
pack("exit", "ships", name="HOLD UNTIL THE LAST SHIPS SAIL",
     about="Minato: everyone left runs for the quay and the last ships; hold the quay until they cast off (the coast's port only, the only way out there; elsewhere the last convoy).",
     threat=2, weight={"all": 3}, needs="town:port", **{"else": "last"},
     entry={"mode": "any"}, exit={"mode": "any", "at": "role:town.exit"},
     facts=[{"en": "EXIT: HOLD THE QUAY TILL THE SHIPS SAIL", "ja": "撤収：出港まで岸壁を死守", "when": "brief"}],
     # (two minutes on the quay was a minute of nothing in the middle: tools/sortie/pace_audit.py. Packs rush the
     # crowd on the quay 35 s and 80 s in, round the flank and down the main axis, and a last one 25 s into the sailing)
     # (by sea, 2026-10-22: twice what they were, the last ships' quay the whole climax now; no convoy to escort)
     formations=[wave("quay_rush1", "flank", 80, {"tank": 0.55, "warrior": 0.35, "grappler": 0.1}, 120.0, 80.0),
                 wave("quay_rush2", "main", 100, {"tank": 0.5, "warrior": 0.35, "grappler": 0.15}, 140.0, 90.0),
                 wave("quay_rush3", "flank", 90, {"tank": 0.5, "warrior": 0.3, "grappler": 0.2}, 120.0, 80.0)],
     briefing=[{"line": "rf_b_ships", "title": "THE SHIPS", "chip": 4, "cam": {"fit": ["role:town.c", "role:town.port.sail.1"], "pad": 700},
                "do": [{"t": "route", "id": "sail", "pts": "role:town.port.sail", "col": "cyan", "label": "THE WAY OUT TO SEA", "label_at": 1, "secs": 2.0}]}],
     beats=[{"id": "exit_ships_call", "objective": "HOLD THE QUAY - THE LAST SHIPS ARE LOADING", "key": "EVERYONE LEFT IS RUNNING FOR THE QUAY", "waypoint": "role:town.muster", "marker": "near", "marker_r": 400.0, "marker_label": "THE QUAY - EVAC POINT", "pilot": "fight",
             "start": "role:town.hold", "start_heading": "role:town.muster", "lead": {"mode": "fight", "to": "role:town.muster", "speed": 35.0}, "timer": 130.0, "timer_calls": {"30": "st_rf_ev_ships30"},
             "cues": [[0.0, "evac_last", "ships"], [0.0, "music"] + MUSIC_CLIMAX, [0.3, "urgent", "st_rf_ev_ships"], ["+0.3", "say", "st_rf_cp_ships"], ["+0.3", "say", "st_rf_01_quay"],
                      [0.0, "stream", ["w_main1", "w_main2", "w_main3"], "role:town.muster", 30.0, 18.0, 1800.0], [0.0, "music_swell", 3.0, 8.0],
                      [35.0, "wake", "quay_rush1"], [35.0, "advance", "quay_rush1", "role:town.muster", 20.0, 900.0],
                      [80.0, "wake", "quay_rush2"], [80.0, "advance", "quay_rush2", "role:town.muster", 20.0, 950.0]],
             "until": {"timer": True}, "next": "exit_ships_sail"},
            {"id": "exit_ships_sail", "objective": "THE LAST SHIPS ARE SAILING - COVER THEM", "key": "KEEP THEM OFF THE QUAY", "waypoint": "role:town.muster", "marker": "near", "marker_r": 400.0, "marker_label": "THE QUAY - EVAC POINT", "pilot": "fight",
             "start": "role:town.muster", "start_heading": "role:town.port.sail.0", "lead": {"mode": "fight", "to": "role:town.muster", "speed": 35.0},
             "cues": [[0.0, "evac_ships"], [0.6, "urgent", "st_rf_ev_sail"], ["+0.3", "say", "st_rf_03_horn"],
                      [25.0, "wake", "quay_rush3"], [25.0, "advance", "quay_rush3", "role:town.muster", 20.0, 900.0]],
             "until": {"ships_out": True, "t": 150.0}, "next": "exit_ships_end"},
            {"id": "exit_ships_end", "objective": "FALL BACK", "key": "FOLLOW TAKA-1", "waypoint": "lead", "pilot": "follow",
             "start": "role:town.muster", "start_heading": "role:town.exit", "lead": {"mode": "route", "to": "role:town.exit", "speed": 70.0, "agl": 14.0},
             "cues": [[0.0, "stream", "off"], [0.0, "evac_close"], [0.0, "hunt_done"], [0.0, "mark_end", "S"], [0.3, "evac_verdict_ships"], [3.0, "music_out", 8.0]],
             "until": {"arrive": 450.0, "t": 80.0}, "next": "@next"}])
pack("exit", "fallback", name="HOLD, THEN FALL BACK",
     about="Hold until the last convoys have gone, then fall back to the line and leave the town to them: whoever isn't out by then isn't getting out. (By road only; by sea: the last ships.)",
     threat=1, weight={"all": 2}, needs="evac_road", **{"else": "ships"},
     entry={"mode": "any"}, exit={"mode": "any", "at": "role:town.exit"},
     facts=[{"en": "EXIT: HOLD, THEN FALL BACK TO THE LINE", "ja": "撤収：時間まで死守し後退", "when": "brief"}],
     # (the hold's last push: a pack for the square while the last convoys board, 12 s in; the hold used to go quiet
     # for most of its two minutes, tools/sortie/pace_audit.py)
     formations=[wave("fb_push", "main", 50, {"tank": 0.5, "warrior": 0.35, "grappler": 0.15}, 140.0, 90.0)],
     briefing=[{"line": "rf_b_fallback", "title": "THE WITHDRAWAL", "chip": 4, "cam": {"fit": ["role:town.c", "role:town.exit"], "pad": 700},
                "do": [{"t": "route", "id": "fb", "pts": ["role:town.hold", "role:town.exit"], "col": "cyan", "dashed": True, "flight": 4, "label": "FALL BACK ON THE ORDER", "secs": 2.0}]}],
     beats=[{"id": "exit_fb_hold", "objective": "HOLD UNTIL THE TOWN IS EMPTY", "key": "THE LAST CONVOYS ARE LOADING", "waypoint": "evac_hot", "marker": "near", "marker_r": 600.0, "marker_label": "HOLD", "pilot": "fight",
             "start": "role:town.hold", "start_heading": "role:town.axes.main.near", "lead": {"mode": "hold", "to": "role:town.hold", "give": {"to": "role:town.c", "standoff": 260.0}}, "timer": 80.0,
             # (30 s to go: "the last of them are boarding!" only while they are: scripts/evac.gd evac_boarding_say. As a
             # timer call it was said with the last convoy long gone, empty, and the lot deserted)
             "cues": [[0.0, "evac_last"], [0.0, "music"] + MUSIC_CLIMAX, [0.3, "urgent", "st_rf_cp_fb_hold"], ["+0.3", "say", "st_rf_01_last"], [0.0, "music_swell", 3.0, 8.0],
                      [12.0, "wake", "fb_push"], [12.0, "advance", "fb_push", "role:town.muster", 20.0, 850.0], [50.0, "evac_boarding_say", "st_rf_ev_30s"]],
             # (rolled_for: the last convoys gone 15 s and the flight falls back: it used to hold an empty town to the
             # timer, a minute of nothing, tools/sortie/pace_audit.py)
             "until": {"timer": True, "town_empty": True, "rolled_for": 15.0}, "next": "exit_fb_go"},
            {"id": "exit_fb_go", "objective": "FALL BACK TO THE LINE", "key": "FOLLOW TAKA-1 - THE TOWN IS LOST", "waypoint": "lead", "pilot": "follow",
             "start": "role:town.hold", "start_heading": "role:town.exit", "lead": {"mode": "route", "to": "role:town.exit", "via": ["role:town.lot"], "speed": 60.0, "agl": 14.0},
             # ("there are still people..." only if there are: the town can be empty when the order comes, the last
             # convoys gone; then CP's "that's time... the town is abandoned" is the SL's "we're pulling out! On me!")
             "cues": [[0.0, "evac_close"], [0.0, "hunt_done"], [0.0, "mark_end", "F"], [0.3, "evac_left_say", "st_rf_cp_fallback", "st_sj_01_recall", True], ["+0.3", "evac_left_say", "st_rf_ev_goodbye"], ["+0.4", "evac_left_say", "st_rf_03_leaving"],
                      [0.0, "stream", ["w_main1", "w_main2", "w_main3"], "flight", 30.0, 22.0, 1500.0], [6.0, "music_out", 10.0]],
             "until": {"arrive": 450.0, "t": 110.0}, "next": "@next"}])

# ---------------------------------------------------------------- RTB
pack("rtb", "home", name="RTB",
     about="Home on the deck, flown: the flight talks it down for the outcome on the way (StorySortie's wind-down, 30-45 s, Backspace skips), then the debrief fades in. rtb_abort is the withdrawal (bingo / no ammo / ordered out) from any stage before the evacuation's done: the town is abandoned.",
     threat=0, weight={"all": 1}, entry={"mode": "any"}, exit={"mode": "any"},
     beats=[{"id": "rtb_home", "objective": "RTB - {home_name}", "key": "FOLLOW TAKA-1 - NOE, HOME", "waypoint": "lead", "pilot": "follow", "start": "@prev_exit", "start_heading": "home",
             "lead": {"mode": "route", "to": "home", "via": ["role:rtb.this.back"], "speed": 110.0, "agl": 12.0, "pick_up": True, "land": True},
             "cues": [[0.0, "stream", "off"], [0.0, "supply_watch", False], [1.0, "say", "st_rf_01_rtb"], ["+0.3", "say", "st_rf_cp_rtb"], ["+1.0", "evac_verdict"], ["+1.0", "say", "st_rf_02_home"]],
             # (home when every convoy is through the line or lost: the people still on the road count when they get there)
             "until": {"road_clear": True, "all_cues": True, "t": 120.0}, "next": "rtb_wind"},
            {"id": "rtb_wind", "objective": "RTB - {home_name}", "key": "FOLLOW TAKA-1 - NOE, HOME", "waypoint": "lead", "pilot": "follow", "start": "@prev_exit", "start_heading": "home",
             "lead": {"mode": "route", "to": "home", "via": ["role:rtb.this.back"], "speed": 110.0, "agl": 12.0, "pick_up": True, "land": True},
             "cues": [[0.0, "winddown", 30.0, 45.0]],
             "until": {"winddown": True, "t": 90.0}, "next": "rtb_end"},
            {"id": "rtb_end", "objective": "RTB - {home_name}", "key": "FOLLOW TAKA-1 - NOE, HOME", "waypoint": "lead", "pilot": "follow", "start": "@prev_exit", "start_heading": "home",
             "lead": {"mode": "route", "to": "home", "via": ["role:rtb.this.back"], "speed": 110.0, "agl": 12.0, "pick_up": True, "land": True},
             "cues": [[0.0, "end_sortie", 1.0]]},
            {"id": "rtb_abort", "objective": "WITHDRAW - THE TOWN IS ABANDONED", "key": "FOLLOW TAKA-1 - NOE, HOME", "waypoint": "lead", "pilot": "follow", "start": "@prev_exit", "start_heading": "home",
             "lead": {"mode": "route", "to": "home", "via": ["role:town.exit", "role:rtb.this.back"], "speed": 105.0, "agl": 12.0, "pick_up": True, "land": True},
             # (the SL's withdrawal call (bingo / dry / ordered out) goes first, then evacuation control begging them to stay:
             # "+0.4" waits for it; it used to be [0.4], before the call. The wind-down after the abort's own talk, not over it:
             # started at 0 it ran out its 45 s under these lines and said one step of four)
             "cues": [[0.0, "stream", "off"], [0.0, "supply_watch", False], [0.0, "evac_follow", False], [0.0, "evac_abandon"], [0.0, "mark_end", "X"], [0.0, "music_cut"],
                      ["+0.4", "over", "st_rf_ev_dontgo"], ["+0.4", "urgent", "st_rf_cp_abort"], ["+0.3", "say", "st_rf_03_abort"], ["+0.6", "say", "st_rf_02_sorry"],
                      ["+0.5", "winddown", 30.0, 45.0]],
             "until": {"winddown": True, "t": 130.0}, "next": "rtb_end"},
            # Every convoy gone (burned in the lot or on the road) with people still in the town: nothing left to hold
            # for (scripts/evac.gd lost_all; StorySortie._convoys_lost_out enters this from any stage of the evacuation:
            # the fallback's "hold two more minutes, that gets the last convoys out" used to play on over a lot of burning
            # buses). A scream on the army net and then nothing, the music gone; evacuation control, CP's order, the SL's
            # "pull back", the wing's anger and grief; then the wind-down (withdraw: FAILURE - WITHDRAWN, THE CONVOYS WERE LOST).
            {"id": "rtb_lost", "objective": "FALL BACK - THE CONVOYS ARE GONE", "key": "FOLLOW TAKA-1 - NOE, HOME", "waypoint": "lead", "pilot": "follow", "start": "@prev_exit", "start_heading": "home",
             "lead": {"mode": "route", "to": "home", "via": ["role:town.exit", "role:rtb.this.back"], "speed": 105.0, "agl": 12.0, "pick_up": True, "land": True},
             "cues": [[0.0, "stream", "off"], [0.0, "supply_watch", False], [0.0, "evac_follow", False], [0.0, "evac_abandon"], [0.0, "mark_end", "X"], [0.0, "music_cut"],
                      [0.0, "evac_net_last", "cv_8"], [0.0, "callouts", "off"],
                      [2.5, "urgent", "st_rf_ev_none"], ["+0.4", "urgent", "st_rf_cp_none"], ["+0.3", "say", "st_rf_01_pullback"], ["+0.6", "say", "st_rf_03_burning"],
                      ["+0.6", "say", "st_rf_02_sorry"], ["+0.5", "winddown", 30.0, 45.0]],
             "until": {"winddown": True, "t": 140.0}, "next": "rtb_end"}])

# ---------------------------------------------------------------- the type
# REFUGEE v3 (scripts/evac_pressure.gd): the events' formations by grade (the Destroyer-class pack all Destroyer-class,
# 2 / 2 / 3 / 4 / 4 of them from D to S after the grade's count; the laser window's group n Laser-class) ...
def ev_groups(dd_k, lz_lasers, quay_k=1.0):
    g = {"ev_dd": {"count": dd_k, "mix": {"destroyer": 1.0}}, "ev_lz": {"lasers": lz_lasers}}
    if quay_k != 1.0:
        # (Minato's own packs for the streets and the quay, by the grade: measured 2026-10-23, the test pilot kept alive,
        # overland they met the flight first and A saved 71-85 % by sea)
        for q in ("q_street1", "q_street2", "q_quay1", "q_quay2", "q_bay"):
            g[q] = {"count": quay_k}
    return g


# ... and the lulls and the events: lull_every s at least between them (after a peak), lull_s s each, the first not before
# lull_first; lull_board the boarding's x during one. events: how many (n [lo, hi]) and which (w: weights). Harder grades:
# rarer, shorter lulls, more events and fewer of them help.
EV_KNOBS = {
    "D": {"lull_every": 85.0, "lull_s": 40.0, "lull_first": 70.0, "lull_board": 2.0, "events": {"n": [1, 1], "w": {"relief": 4, "destroyers": 1}}},
    "C": {"lull_every": 95.0, "lull_s": 34.0, "lull_first": 75.0, "lull_board": 1.9, "events": {"n": [1, 2], "w": {"relief": 3, "destroyers": 2, "lasers": 1}}},
    # (B / A: the relief rarer - with it every B / A test by sea saved 95-100 %)
    # (and a smaller column there: one tank, two IFVs, a jeep)
    "B": {"lull_every": 110.0, "lull_s": 28.0, "lull_first": 80.0, "lull_board": 1.8, "relief": [["mbt", 1], ["ifv", 2], ["jeep", 1]],
          "events": {"n": [1, 2], "w": {"relief": 1, "destroyers": 3, "lasers": 2}}},
    "A": {"lull_every": 130.0, "lull_s": 18.0, "lull_first": 90.0, "lull_board": 1.5, "release_k": 0.66, "relief": [["mbt", 1], ["ifv", 2], ["jeep", 1]],
          "events": {"n": [2, 3], "w": {"relief": 0.5, "destroyers": 4, "lasers": 3}}},
    # (S: "no help": the relief never comes)
    "S": {"lull_every": 150.0, "lull_s": 13.0, "lull_first": 100.0, "lull_board": 1.4, "release_k": 0.72, "early_go": False,
          "events": {"n": [2, 3], "w": {"destroyers": 3, "lasers": 3}}},
}


def ev_knobs(g):
    return EV_KNOBS[g]


SORTIE = {
    "_doc": "REFUGEE EXTRACTION as a modular sortie (docs/sortie_modules.md; compiled by scripts/sortie_gen.gd, run by scripts/story.gd in sortie mode with scripts/story_sortie.gd's extras and scripts/evac.gd's evacuation). Written by tools/sortie/gen_refugee.py: edit that and re-run it. Places are role:town.<path>, the rolled town's (the zone role table's \"evac\" block).",
    "id": "refugee",
    "stages": [
        {"id": "start", "name": "START", "variants": ["pad", "farp", "station"]},
        {"id": "town", "name": "TOWN", "variants": ["large", "small", "port"]},
        {"id": "threat", "name": "THREAT", "variants": ["one", "two", "sea"]},
        {"id": "support", "name": "SUPPORT", "variants": ["both", "army", "guns", "none"]},
        {"id": "comp", "name": "COMPLICATION", "variants": ["none", "breakdown", "bridge", "lasers", "trapped", "grapplers"]},
        {"id": "exit", "name": "EXIT", "variants": ["last", "ships", "fallback"]},
        {"id": "rtb", "name": "RTB", "variants": ["home"]},
    ],
    "_grades_doc": "The DIFFICULTY grades (the board's D/C/B/A/S row; docs/sortie_modules.md): each allowed grade's tier word, threat band, per-stage weights (a variant missing from a stage's table: never at that grade), BETA knobs (count, speed, assault) and the evacuation's knobs (evac: civ_k the town's civilians, time_k the evacuation's length: longer is harder). D is offered here: the gentle one (a small town, one axis, help, little going wrong) - still a real fight.",
    "grades": {
        "order": ["D", "C", "B", "A", "S"], "default": "B",
        "D": {"allowed": True, "tier": "hard", "min_threat": 2, "max_threat": 8,
              "desc": "The gentle one: a small town, one axis, the army and the guns with you, little going wrong. Smaller herds. Still a fight.",
              "desc_ja": "穏やかな任務：小さな町、一方向からの敵、陸軍と砲兵の支援、想定外は少なめ。群れも小さい。それでも戦闘だ。",
              "weights": {"start": {"station": 3, "farp": 2}, "town": {"small": 3, "large": 1}, "threat": {"one": 1}, "support": {"both": 3, "army": 2},
                          "comp": {"none": 3, "breakdown": 1, "trapped": 1}, "exit": {"last": 2, "fallback": 2}, "rtb": {"home": 1}},
              "beta": {"count": 0.65, "speed": 1.0, "assault": 1.0, "mix_cap": {"destroyer": 0.015, "grappler": 0.04},
                       "groups": {"charge": {"count": 0.6, "mix": {"destroyer": 0.25, "tank": 0.55, "warrior": 0.2}}, "last_charge": {"count": 0.6, "mix": {"destroyer": 0.25, "tank": 0.55, "warrior": 0.2}},
                                  "rear": {"lasers": 0}, "last_ambush": {"count": 0.6}, **ev_groups(1.0, 3)}},
              "evac": {"civ_k": 0.85, "time_k": 0.9, "bus_hp": 1.6, "escort_ambush": 0.6, "escort_stall": False, **ev_knobs("D")}},
        "C": {"allowed": True, "tier": "hard", "min_threat": 4, "max_threat": 10,
              "desc": "Support likely, one axis most of the time, a complication now and then.",
              "desc_ja": "支援はおおむねあり。多くは一方向。時折、想定外の事態。",
              "weights": {"start": {"farp": 3, "station": 2, "pad": 1}, "town": {"small": 2, "large": 2, "port": 1}, "threat": {"one": 3, "two": 1},
                          "support": {"both": 2, "army": 2, "guns": 1}, "comp": {"none": 2, "breakdown": 2, "bridge": 1, "trapped": 2},
                          "exit": {"last": 2, "ships": 1, "fallback": 2}, "rtb": {"home": 1}},
              "beta": {"count": 0.8, "speed": 1.0, "assault": 1.0, "mix_cap": {"destroyer": 0.02, "grappler": 0.05},
                       "groups": {"charge": {"count": 0.6, "mix": {"destroyer": 0.32, "tank": 0.5, "warrior": 0.18}}, "last_charge": {"count": 0.6, "mix": {"destroyer": 0.32, "tank": 0.5, "warrior": 0.18}},
                                  "rear": {"lasers": 1}, "last_ambush": {"count": 0.8}, **ev_groups(1.0, 3)}},
              "evac": {"civ_k": 1.0, "time_k": 1.0, "bus_hp": 1.3, "escort_ambush": 0.8, "escort_stall": True, **ev_knobs("C")}},
        "B": {"allowed": True, "tier": "harder", "min_threat": 7, "max_threat": 13,
              "desc": "Anything can come up: two axes or the sea, thin support, something going wrong.",
              "desc_ja": "何が起きてもおかしくない：二方向や海からの上陸、手薄な支援、想定外の事態。",
              "weights": {"start": {"pad": 2, "farp": 2, "station": 1}, "town": {"large": 2, "small": 1, "port": 2}, "threat": {"one": 2, "two": 2, "sea": 2},
                          "support": {"both": 1, "army": 2, "guns": 2, "none": 1}, "comp": {"none": 1, "breakdown": 2, "bridge": 2, "lasers": 1, "trapped": 2, "grapplers": 1},
                          "exit": {"last": 3, "ships": 2, "fallback": 2}, "rtb": {"home": 1}},
              "beta": {"count": 1.0, "speed": 1.0, "assault": 1.0, "mix_cap": {"destroyer": 0.03},
                       "groups": {"charge": {"count": 0.8, "mix": MIX_CHARGE}, "last_charge": {"count": 0.8, "mix": MIX_CHARGE}, "br_charge": {"mix": {"destroyer": 0.8, "tank": 0.2}},
                                  **ev_groups(1.0, 4, 1.1)}},
              "evac": {"civ_k": 1.0, "time_k": 1.0, "bus_hp": 1.0, "escort_ambush": 1.0, "escort_stall": True, **ev_knobs("B")}},
        "A": {"allowed": True, "tier": "brutal", "min_threat": 10, "max_threat": 16,
              "desc": "The bad roll: the big towns, two axes or the sea, little or no help, Laser-class or Grappler-class in it. Bigger herds.",
              "desc_ja": "悪い目：大きな町、二方向か海から、支援はほぼなし、レーザー級か要撃級。群れも大きい。",
              "weights": {"start": {"pad": 3, "farp": 1, "station": 1}, "town": {"large": 2, "port": 3, "small": 1}, "threat": {"one": 1, "two": 3, "sea": 3},
                          "support": {"army": 1, "guns": 2, "none": 3}, "comp": {"breakdown": 2, "bridge": 2, "lasers": 3, "trapped": 2, "grapplers": 3},
                          "exit": {"last": 3, "ships": 2, "fallback": 1}, "rtb": {"home": 1}},
              "beta": {"count": 1.2, "speed": 1.0, "assault": 1.0, "groups": {"last_ambush": {"count": 1.3}, **ev_groups(1.0, 4, 1.4)}},
              "evac": {"civ_k": 1.1, "time_k": 1.08, "bus_hp": 0.9, "escort_ambush": 1.3, "escort_stall": True, **ev_knobs("A")}},
        "S": {"allowed": True, "tier": "brutal", "min_threat": 12,
              "desc": "No help, the worst town, the worst way in, the worst thing going wrong, the biggest herds. A massacre waiting to happen.",
              "desc_ja": "支援なし、最悪の町、最悪の侵攻路、最悪の想定外、最大の群れ。虐殺の一歩手前。",
              "weights": {"start": {"pad": 3, "station": 1}, "town": {"large": 2, "port": 3}, "threat": {"two": 2, "sea": 3},
                          "support": {"guns": 1, "none": 4}, "comp": {"breakdown": 1, "bridge": 1, "lasers": 3, "grapplers": 3},
                          "exit": {"last": 3, "ships": 2}, "rtb": {"home": 1}},
              "beta": {"count": 1.45, "speed": 1.05, "assault": 1.0, "groups": {"last_ambush": {"count": 1.6}, **ev_groups(0.92, 5, 1.5)}},
              "evac": {"civ_k": 1.2, "time_k": 1.15, "bus_hp": 0.8, "escort_ambush": 1.6, "escort_stall": True, **ev_knobs("S")}},
    },
    "abort_stages": ["start", "town", "threat", "support", "comp", "exit"],
    "_evac_names_doc": "The evacuation's words the packs take as {key}, by road; a town's own (the zone role table's evac.<kind>.names: Minato, by sea) over them (scripts/sortie_gen.gd).",
    "evac_names": {"evac_watch": "KILL WHAT COMES - WATCH THE CONVOYS", "evac_guard": "THE ROAD - DON'T LET THEM AT THE CONVOYS", "hold_obj": "HOLD {town_name}",
                   "hold2_obj": "HOLD {town_name} - THEY'RE COMING HARDER", "hold_label": "HOLD", "trapped_key": "KILL THE PACK AT THEM - THEY'LL RUN FOR THE BUSES"},
    "objective": {"kind": "evac", "min_saved": 0.6, "_doc": "The sortie's objective for its mission status (scripts/mission_status.gd): the evacuation ran to its end with the flight on station (not withdrawn) and at least 60% of the town got out (Evac.objective_done)."},
    "generic_alias": {},
    "evac": {"bus_cap": 60, "truck_cap": 40, "fig_budget": 760, "breakdown_s": 70.0,
             "name": "{town_name}", "name_ja": "{town_name_ja}", "c": "role:town.c", "r": "role:town.r", "muster": "role:town.muster", "lot": "role:town.lot",
             "districts": "role:town.districts", "routes": "role:town.routes", "exit": "role:town.exit", "axes": "role:town.axes", "hold": "role:town.hold",
             "breakdown": "role:town.breakdown", "bridge": "role:town.bridge", "trapped": "role:town.trapped"},
    "mission": {
        "zone": "kitayama",
        "weather": "overcast",
        "player_wing": "TAKA",
        "generated_wing": True,
        "propellant_capacity": 100.0,
        "steps": ["DEPLOY", "THE TOWN", "HOLD", "THE WAY OUT"],
        "briefer": {"name": "COL. KUZE", "portrait": "hq"},
        "params": [["FLIGHT", "Taka Flight: four TSF"], ["PROPELLANT", "One tank, no resupply. Bingo is called on the flight's lowest tank: recalled means leaving the town"], ["CHAFF", "1 load per pilot (Y)"]],
        "_formations_doc": "A rear guard far up the main axis: three Laser-class whose sight lines put a ceiling over the town (fly high over the streets and they'll see you); every stage's own BETA come from its pack.",
        "formations": [{"group": "rear", "at": "role:town.axes.main.from", "rx": 180.0, "rz": 140.0, "count": 70, "lasers": 3, "laser_spread": 60.0, "drift": 0.0, "mix": {"tank": 0.6, "warrior": 0.4}}],
        "allies": [],
        "defences": {"_doc": "The army's line behind the town (the convoys drive through it to safety): a two-row fire trench.", "seed": 43, "garrison": "full",
                     "lines": [{"line": "role:front.line", "front": "role:front.front_dir", "depth": 2, "row_gap": 70, "comm_every": 280, "bunkers": 4, "pillboxes": 2, "ammo": 2, "searchlights": 900,
                                "guns": [{"type": "hmg", "count": 10}, {"type": "autocannon", "count": 4}, {"type": "heavy", "count": 2}, {"type": "mortar", "count": 3}]}]},
    },
    "story": {
        "title": "TAKA FLIGHT",
        "flight_name": "TAKA",
        "debrief_title": "REFUGEE EXTRACTION",
        "player_label": "04",
        "sortie": True,
        "player_spot": [0.0, 0.0],
        "beta_speed": 1.0,
        "radio_tail": 0.35,
        "queue_expire": 25.0,
        "death_debrief": 9.0,
        "death_cams": True,
        "flight": [],
        "flight_slots": {"01": [0.0, 0.0, 0.0], "02": [-80.0, 0.0, 70.0], "03": [80.0, 0.0, 70.0]},
        "flight_flanks": {"01": [0.0, 0.0, -40.0], "02": [-90.0, 0.0, 10.0], "03": [90.0, 0.0, 10.0]},
        "laser_far": {"from": 8000.0, "min_elev_deg": 0.07, "earth_k": 1.333},
        "follow": {"who": "01", "r": 900.0, "back_r": 400.0, "after": 8.0, "every": 12.0, "forgive": 60.0, "say": ["st_sj_01_form_a", "st_sj_01_form_b", "st_sj_01_form_c"],
                   "slave": {"say": "st_sj_01_slave", "release": "", "label": "TAKA 01", "min": 6.0, "max": 40.0, "hold": 1.5}},
        "success_endings": ["L", "S", "F"],
        "_success_doc": "Story-side endings (the grade is MissionStatus's from Evac.objective_done and the losses): L the last convoy escorted (out or lost), S the ships sailed, F held then fell back. X: withdrawn before the evacuation was done (the town abandoned). Dying is dying.",
    },
    "briefing_open": [
        {"line": "rf_b_open", "title": "REFUGEE EXTRACTION - {town_name}", "cam": {"fit": ["role:start.this", "role:town.c"], "pad": 1500}, "params": ["FLIGHT"],
         "do": [{"t": "mark", "at": "role:town.c", "kind": "cp", "label": "{town_name}", "keep": True}, {"t": "area", "id": "town", "at": "role:town.c", "r": 700, "label": "EVACUATING", "col": "cyan", "delay": 0.8, "keep": True}]},
    ],
    "briefing_close": [
        {"line": "rf_b_fuel", "title": "PROPELLANT - AND WHAT BINGO MEANS", "params": ["PROPELLANT", "CHAFF"]},
        {"line": "rf_b_close", "title": "GO", "secs": 5.0},
    ],
}

TEMPLATE = {
    "id": "refugee_evac",
    "name": "REFUGEE EXTRACTION",
    "board_art": "res://assets/board/refugee_evac.png",
    "name_ja": "避難民救出作戦",
    "difficulty": "B",
    "difficulty_name": "HARD",
    "simulation": False,
    "order": 4,
    "category": "sortie",
    "_doc": "A MODULAR sortie (docs/sortie_modules.md): the template; \"sortie\": \"refugee\" names the type in data/sorties/refugee/ (written by tools/sortie/gen_refugee.py). A town is evacuating: the flight holds the BETA off it until the last of them are out.",
    "sortie": "refugee",
    "zone": "kitayama",
    "zones": {"kitayama": 1, "coast": 1},
    "player_wing": "TAKA",
    "radio_alias": {"cp_down_four": ["cp_down_four_{flight}", "cp_down_four_taka"], "signal_lost_04": ["signal_lost_04_{flight}", "signal_lost_04_taka"], "grief_01a": ["grief_01b"]},
    "description": "REFUGEE EXTRACTION: a town is evacuating and the BETA are coming. Taka Flight holds them off the streets and the road out while the buses and the army trucks (on the coast, at Minato, ship after ship from the quay) take the people away: every civilian counts, and the town's evacuation control will tell you which side is breaking. Every sortie is different: which town, which way they come, who's there to help, what goes wrong, and how it ends. Command briefs what it knows.",
}


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, d in packs.items():
        with open(os.path.join(OUT, name + ".json"), "w", encoding="utf-8", newline="\n") as f:
            json.dump(d, f, ensure_ascii=False, indent=1)
            f.write("\n")
    # (the sky rolled per sortie: kept here so a re-run doesn't drop it)
    SORTIE["_weathers_doc"] = "The sky is rolled per sortie (SortieGen subs.weather, scripts/weather.gd presets; the Developer 2026-10-13: vary things up: moody sunsets, gloomy overcast and rain)."
    SORTIE["weathers"] = {"clear": 3, "overcast": 4, "dusk": 2, "rain": 2, "fog": 1}
    with open(os.path.join(OUT, "sortie.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(SORTIE, f, ensure_ascii=False, indent=1)
        f.write("\n")
    with open(os.path.join(ROOT, "data", "missions", "refugee_evac.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(TEMPLATE, f, ensure_ascii=False, indent=1)
        f.write("\n")
    print("wrote %d packs + sortie.json + refugee_evac.json" % len(packs))


if __name__ == "__main__":
    main()
