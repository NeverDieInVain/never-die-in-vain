#!/usr/bin/env python3
"""LASERJAGD (NEW)'s two hold exits (docs/laserjagd_v2.md): data/sorties/laserjagd_v2/exit_hold.json (briefed: the
bombers late, a short hold with the relief and resupply) and exit_late.json (the A / S surprise: briefed as on time,
then the same hold). They share the hold's beats, so they're written from here: edit this, run it.

  python tools/sortie/gen_lj2_exits.py
"""
import json
import os

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "data", "sorties", "laserjagd_v2")

HOLD = "role:front.hold"

RESUPPLY = {
    "convoy": {"frame": "role:resupply.frame", "yaw": "role:resupply.yaw", "route": "role:resupply.route", "park": "role:resupply.park", "bays": 2,
               "speed": 14.0, "trucks": ["frame", "ammo", "fuel"],
               "ambush": {"group": "convoy_ambush", "at": 0.4, "ahead": 260.0, "speed": 17.0}},
    "drop": {"rounds": 3, "delay": 35.0, "sigma": 60.0, "wild": 0.18, "fail": 0.06, "torn": 0.1, "chute_agl": 300.0, "battery": "role:battery.guns", "pack": ""},
}
RESUPPLY_NOGUNS = {"convoy": RESUPPLY["convoy"]}
FORMS = [{"group": "convoy_ambush", "at": "role:resupply.ambush", "rx": 70.0, "rz": 40.0, "count": 60, "asleep": True, "drift": 0.0,
          "mix": {"tank": 0.45, "warrior": 0.4, "grappler": 0.15}}]


def hold_beats():
    return [
        {"id": "exit_hold", "objective": "HOLD THE LINE TILL THE BOMBERS COME - RESUPPLY BEHIND YOU", "key": "JUMP MODE - ON THE LINE",
         "waypoint": HOLD, "marker": "near", "marker_r": 600.0, "marker_label": "HOLD", "pilot": "fight", "director": "hold",
         "start": HOLD, "start_heading": "role:front.hold_watch", "timer": 150.0, "timer_calls": {},
         "lead": {"mode": "plan", "to": HOLD, "speed": 130.0, "agl": 14.0, "end": "post"},
         "cues": [[0.0, "convoy_call"], [0.0, "supply_watch", True], [0.0, "relief", HOLD, "role:front.approach", "v2_hold"],
                  [1.0, "urgent", "st_sj_ln_here"], ["+0.2", "say", "st_sj_01_hold"], [10.0, "supply_drop", "flight", 3]],
         "until": {"timer": True, "recalled": "exit_hold_recall"}, "next": "exit_hold_final"},
        {"id": "exit_hold_final", "objective": "HOLD THE LINE - BOMBERS ON FINAL", "key": "STAY ON THE LINE - THE CARPET IS COMING",
         "waypoint": HOLD, "marker": "near", "marker_r": 600.0, "marker_label": "HOLD", "pilot": "fight",
         "start": HOLD, "start_heading": "role:front.hold_watch",
         "lead": {"mode": "plan", "to": HOLD, "speed": 130.0, "agl": 14.0, "end": "post"},
         "cues": [[0.0, "bombers", "nest", 40.0], [0.3, "urgent", "st_sj_bl_checkin"], ["+0.2", "say", "st_sj_cp_cleared"], ["+0.3", "say", "st_sj_ln_final"]],
         "until": {"bombs_done": True, "t": 150.0, "recalled": "exit_hold_recall"}, "next": "exit_hold_after"},
        {"id": "exit_hold_after", "objective": "HOLD AT {front_name}", "key": "THE VALLEY IS GONE - HOLD ON TAKA-1",
         "waypoint": HOLD, "marker": "near", "marker_r": 600.0, "marker_label": "HOLD: {front_name}", "pilot": "follow",
         "start": HOLD, "start_heading": "role:front.c",
         "lead": {"mode": "plan", "to": HOLD, "speed": 110.0, "agl": 14.0, "end": "post"},
         "cues": [[0.0, "supply_watch", False], [0.0, "mark_end", "B"], [1.0, "say", "st_sj_cp_payoff"], ["+0.4", "say", "st_sj_01_payoff"],
                  ["+0.4", "say", "st_sj_02_bled"], ["+0.5", "say", "st_sj_03_gone"], [2.0, "convoy_pack"]],
         "until": {"cues": 1.0, "t": 40.0}, "next": "@next"},
        {"id": "exit_hold_recall", "objective": "RECALLED - OUT OF THE FIGHT", "key": "FOLLOW TAKA-1", "waypoint": "role:front.c", "pilot": "follow",
         "start": HOLD, "start_heading": "role:front.c",
         "lead": {"mode": "plan", "to": "role:front.c", "speed": 110.0, "agl": 14.0, "end": "orbit"},
         "cues": [[0.0, "supply_watch", False], [0.0, "mark_end", "R"], [0.5, "say", "st_sj_ln_dry"], [1.0, "convoy_pack"], [1.0, "bombers", "nest", 60.0]],
         "until": {"cues": 0.8, "t": 20.0}, "next": "@next"},
    ]


def back_beat(bid, cues):
    return {"id": bid, "objective": "FALL BACK TO THE LINE", "key": "FOLLOW TAKA-1 - NOE", "waypoint": HOLD, "pilot": "follow",
            "start": "role:exit.extract", "start_heading": HOLD,
            "lead": {"mode": "plan", "to": HOLD, "via": ["role:exit.extract"], "speed": 140.0, "agl": 14.0, "end": "post"},
            "cues": cues, "until": {"arrive": 350.0}, "next": "exit_hold"}


def hold_brief(line):
    return [{"line": line, "title": "GET CLEAR - THE BOMBERS LATE: HOLD THE LINE", "chip": 5, "cam": {"fit": ["role:nest.sector", HOLD, "role:resupply.from"], "pad": 1200},
             "do": [{"t": "route", "id": "out", "pts": ["role:nest.sector", "role:exit.extract", HOLD], "col": "cyan", "dashed": True, "flight": 4, "label": "BACK TO THE LINE", "secs": 2.0},
                    {"t": "mark", "at": HOLD, "kind": "rally", "label": "HOLD HERE - ABOUT TWO MINUTES"},
                    {"t": "route", "id": "convoy", "pts": ["role:resupply.route"], "col": "green", "dashed": False, "flight": 3, "label": "SUPPLY CONVOY", "secs": 2.0},
                    {"t": "mark", "at": "role:resupply.frame", "kind": "lz", "label": "RELOADING FRAME", "col": "green"}]
             + ([{"t": "area", "at": "role:resupply.drop", "r": 300.0, "label": "SUPPLY CANISTERS (SCATTER)", "col": "amber"}] if line == "sj_b_resupply_late" else [])}]


hold = {
    "stage": "exit", "id": "hold", "name": "GET CLEAR - THE BOMBERS LATE: HOLD THE LINE",
    "_gen": "tools/sortie/gen_lj2_exits.py",
    "about": "Stage 4 + 5, briefed: the bombers will be late (re-arming), so after the kill the flight falls back to the line and holds it on the clock: 2:00 at C / B, 2:15 at A, 2:30 at S (the grade's hold_timer). Inside it: backup TSFs (relief.json's v2_hold: on the line well inside the hold; none at S), the supply convoy and its reloading frame behind the line (ambushed only when the roll says: A / S, now and then), supply canisters if the guns are there, and the director's hold waves (mostly the small classes, a handful of Destroyer-class each; one Destroyer-class charge at A / S, called first). Then the bombers and the payoff.",
    "entry": {"mode": "any"}, "exit": {"mode": "any", "at": HOLD},
    "excludes": [],
    "briefing_mute": ["sj_b_fuel"],
    "params": [["PROPELLANT", "One tank to the line; a supply convoy and canisters at the line. Bingo is called on the flight's lowest tank"]],
    "facts": [{"en": "GET CLEAR: BOMBERS LATE - HOLD THE LINE ~2 MIN, BACKUP AND RESUPPLY", "ja": "離脱：爆撃隊遅延・防衛線で約二分持久（援軍・補給あり）", "when": "brief"},
              {"en": "SUPPLY CONVOY ON THE ROAD", "ja": "補給輸送隊 前進中", "when": "beat:exit_hold"}],
    "formations": FORMS,
    "resupply": RESUPPLY,
    "briefing": hold_brief("sj_b_resupply_late"),
    "with": {"arty:none": {
        "params": [["PROPELLANT", "One tank to the line; the supply convoy and its reloading frame are the only resupply (no guns today). Bingo is called on the flight's lowest tank"]],
        "resupply": RESUPPLY_NOGUNS, "strip_cues": ["supply_drop"], "briefing": hold_brief("sj_b_resupply_conv_late")}},
    "beats": [back_beat("exit_hold_back", [[0.3, "urgent", "st_sj_cp_rs_late"], [6.0, "convoy_call"], ["+0.2", "say", "st_sj_01_back"]])] + hold_beats(),
    "carpet_sweep": ["convoy_ambush"],
}

late = {
    "stage": "exit", "id": "late", "name": "GET CLEAR - THE BOMBERS LATE (A SURPRISE)",
    "_gen": "tools/sortie/gen_lj2_exits.py",
    "about": "Stage 4 + 5, the A / S surprise (the one surprise a roll may have): briefed as the bombing run on time; after the kill CP calls the bombers late (st_lj2_cp_late) and the flight falls back and holds as EXIT hold, with the relief, the convoy (never ambushed: one surprise at a time) and the canisters if there are guns.",
    "entry": {"mode": "any"}, "exit": {"mode": "any", "at": HOLD},
    "facts": [{"en": "GET CLEAR: THE BOMBING RUN", "ja": "離脱：爆撃", "when": "brief"},
              {"en": "THE BOMBERS ARE LATE: HOLD THE LINE", "ja": "爆撃隊遅延：防衛線を守れ", "when": "beat:exit_late"}],
    "formations": [],
    "resupply": {"convoy": {k: v for k, v in RESUPPLY["convoy"].items() if k != "ambush"}, "drop": RESUPPLY["drop"]},
    "briefing": [{"line": "sj_b_bomb", "title": "GET CLEAR - THE BOMBING RUN", "chip": 5, "cam": {"fit": ["role:nest.sector", "role:exit.safe_line"], "pad": 1500},
                  "do": [{"t": "route", "id": "out", "pts": ["role:nest.sector", "role:exit.extract", "role:front.c"], "col": "cyan", "dashed": True, "flight": 4, "label": "SOUTH OF THE EXTRACTION POINT", "secs": 2.0},
                         {"t": "mark", "at": "role:exit.extract", "kind": "rally", "label": "EXTRACTION POINT"},
                         {"t": "bombers", "from": "role:battery.guns", "to": "role:nest.sector", "delay": 1.5}]}],
    "with": {"arty:none": {"resupply": {"convoy": {k: v for k, v in RESUPPLY["convoy"].items() if k != "ambush"}}, "strip_cues": ["supply_drop"]}},
    "beats": [back_beat("exit_late", [[6.0, "urgent", "st_lj2_cp_late"], ["+0.3", "say", "st_sj_01_late"], ["+0.5", "convoy_call"]])] + hold_beats(),
}

for name, d in [("exit_hold", hold), ("exit_late", late)]:
    with open(os.path.join(OUT, name + ".json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(d, f, ensure_ascii=False, indent=1)
        f.write("\n")
    print("wrote", name)
