"""INCURSION: KUNIHARA (the Developer 2026-12-13: "build a mission for it, a BETA incursion where some have slipped past a front line and
need destroying, im thinking streams that come in from 2 or 3 directions, fightingin the city, working up a kill count until mission
complete, no laser ceiling beyond the standard one so it will be easier mission").

Writes data/sorties/incursion/ and data/missions/incursion.json, and its radio lines data/radio_lines_incursion.json (CP's recorded:
the V4 table; the flight's still "unvoiced", subtitles only). docs/missions/incursion_kunihara.md. Re-run after editing; never hand-edit its JSON.
    python tools/sortie/gen_incursion.py

The shape: the forward pad (or the FARP) -> up the south road -> the fight in KUNIHARA -> home.
  streams   THE LANES (scripts/wave_director.gd): the BETA that got past the front come down the low ground between the hills, formation
            after formation, by the north road first; then a second way opens (the Higashidai road, or over the river by the Sawano
            road), and on the "three" roll the third
  the fight the flight goes for the nearest pack in the city ("near:*" round its middle), the whole city its ground
  the count QUOTA kills, everyone's counted (both flights, the tanks); the last fifth once the front has closed the gap: the streams thin
  ceiling   no Laser-class and no strains anywhere on the map: the standing 100 m ceiling alone (LaserNet.OPS_CEIL)
"""
import json
import os
import shutil

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
TYPE = "incursion"
OUT = os.path.join(ROOT, "data", "sorties", TYPE)

# the roll of the ways in: (id, the ways in the order they open, the count)
WAYS = [("north_east", ["north", "east"], 1500), ("north_west", ["north", "west"], 1500), ("three", ["north", "east", "west"], 1800)]
NAME = {"north": "THE NORTH ROAD", "east": "THE HIGASHIDAI ROAD", "west": "THE SAWANO ROAD"}

# the grades: max_total (awake on the map), the gap between formations, how often each way-in roll comes up
GRADES = {
    "C": {"tier": "hard", "count": 0.9, "max": 800, "every": [10.0, 14.0], "ways": {"north_east": 3, "north_west": 3, "three": 1}, "start": {"farp": 2, "pad": 1},
          "desc": "Streams from two directions, seldom three, with room to breathe between them."},
    "B": {"tier": "hard", "count": 1.0, "max": 950, "every": [8.5, 12.0], "ways": {"north_east": 2, "north_west": 2, "three": 2}, "start": {"farp": 1, "pad": 1},
          "desc": "Streams from two or three directions."},
    "A": {"tier": "harder", "count": 1.0, "max": 1100, "every": [7.0, 10.5], "ways": {"north_east": 1, "north_west": 1, "three": 3}, "start": {"farp": 1, "pad": 2},
          "desc": "Mostly three directions, closer together."},
    "S": {"tier": "harder", "count": 1.05, "max": 1250, "every": [6.0, 9.0], "ways": {"three": 1}, "start": {"pad": 1},
          "desc": "Three directions, one formation on the heels of the last."},
}
MIX = {"tank": 0.78, "grappler": 0.15, "warrior": 0.07}

# THE RADIO (who, tags for the recording later, English, Japanese)
LINES = {
    "st_in_cp_launch": ("CP", "[firm]", "Taka Flight, you're cleared to launch. Follow the south road up to Kunihara. There's nothing in your way until you reach the city.",
                        "タカ小隊、発進を許可する。南の街道に沿って国原へ向かえ。市街に着くまで、途中にBETAはいない。"),
    "st_in_01_launch": ("01", "[firm]", "All Taka, follow me up the road. The second flight is coming with us.",
                        "タカ全機、街道沿いについてきて。第二小隊も一緒に行くよ。"),
    "st_in_02_city": ("02", "[quiet]", "I've seen photos of Kunihara. They'd only just finished building it.",
                      "国原って、写真で見たことある。街ができあがったばっかりだったのに。"),
    "st_in_03_city": ("03", "[wry]", "Then let's try not to knock too much of it down.",
                      "じゃあ、なるべく壊さないようにしようぜ。"),
    "st_in_01_ceiling": ("01", "[firm]", "No Laser-class got through the gap. The ones at the front can still see you if you climb, so stay under a hundred metres.",
                         "突破してきた中にレーザー級はいない。でも高く上がれば前線のレーザー級から見える。百メートルより下にいて。"),
    "st_in_01_in": ("01", "[focused] [firm]", "There they are, all through the streets. Taka, weapons free. Use the wide roads and keep moving.",
                    "いたよ、街中に入り込んでる。タカ全機、射撃自由。広い道を使って、足を止めないで。"),
    "st_in_cp_north": ("CP", "[firm]", "CP to Taka. The main stream is coming down the north road, straight at the city. Kill them as they come in.",
                       "CPよりタカ。BETAの主力は北の街道を下って、まっすぐ市街へ向かっている。入ってきたところを叩け。"),
    "st_in_cp_east": ("CP", "[urgent]", "CP to all flights. There's a second stream coming down the Higashidai road. They'll reach the city from the east.",
                      "CPより全機。東台街道を第二の群れが下りてくる。東から市街に入るぞ。"),
    "st_in_cp_west": ("CP", "[urgent]", "CP to all flights. There's a second stream crossing the river on the Sawano road. They'll reach the city from the west.",
                      "CPより全機。第二の群れが沢野街道で川を渡っている。西から市街に入るぞ。"),
    "st_in_01_two": ("01", "[firm]", "Two sides now. Go for whichever group is closest, and don't let them get behind you.",
                     "これで二方向だ。近い群れから片づけて。後ろに回り込まれないように。"),
    "st_in_cp_third": ("CP", "[urgent]", "CP to all flights. We've got a third stream. They've crossed the river and they're coming in from the west.",
                       "CPより全機。第三の群れだ。川を渡って、西から来る。"),
    "st_in_02_three": ("02", "[strained]", "Three sides? How many of them got through?",
                       "三方向から？ いったい何体抜けてきたの？"),
    "st_in_01_three": ("01", "[firm]", "We knew there'd be a lot of them. Stay close to each other and keep shooting.",
                       "多いのは分かってたでしょ。離れすぎないで、撃ち続けて。"),
    "st_in_cp_closed": ("CP", "[relieved] [firm]", "CP to all flights. The front has closed the gap. Nothing else is getting through. What's in the valley now is all that's left.",
                        "CPより全機。前線が突破口を塞いだ。もう後続は来ない。残りは今この谷にいる分だけだ。"),
    "st_in_01_closed": ("01", "[firm]", "You heard them. Let's finish this.",
                        "聞いたね。最後まで片づけるよ。"),
    "st_in_cp_done": ("CP", "[relieved]", "CP to all flights. That's enough of them. The infantry can handle what's left. Good work, come home.",
                      "CPより全機。もう十分だ。残りは歩兵部隊で対処できる。よくやった、帰投しろ。"),
    "st_in_03_done": ("03", "[tired] [wry]", "Hey, look. Most of the city's still standing.",
                      "おい、見ろよ。街、ほとんど残ってるぞ。"),
    "st_in_cp_abort": ("CP", "[firm]", "Understood, Taka. Break off and come home. Another flight will take over in the city.",
                       "了解した、タカ。離脱して帰投しろ。市街は別の小隊に引き継がせる。"),
    "st_in_03_abort": ("03", "[bitter]", "There are still so many of them down there.",
                       "まだあんなに残ってるのに。"),
}

# The recorded lines (eleven_v4, docs/VOICE_PROMPTING.md; CP's 2026-12-21, the Developer: "record them all but make sure japanese kanji
# etc is done properly"): id -> (the one v4 tag, GPT's pick from the scene; v4_say, the reading v4 needs, or None; the picked re-roll's
# salt, or None). A line not here stays "unvoiced" (the flight's 01-03: the Developer is still deciding those).
V4 = {
    "st_in_cp_launch": ("[calm]", "タカ小隊、発進を許可する。南の街道に沿ってくにはらへ向かえ。市街に着くまで、途中にベータはいない。", None),
    "st_in_cp_north": ("[firm]", "CPよりタカ。ベータの主力は北の街道を下って、まっすぐ市街へ向かっている。入ってきたところを叩け。", "2"),
    "st_in_cp_east": ("[tense]", "CPより全機。ひがしだい街道を第二の群れが下りてくる。東から市街に入るぞ。", None),
    "st_in_cp_west": ("[tense]", "CPより全機。第二の群れがさわの街道で川を渡っている。西から市街に入るぞ。", None),
    "st_in_cp_third": ("[tense]", None, "2"),
    "st_in_cp_closed": ("[relieved]", None, None),
    "st_in_cp_done": ("[relieved]", None, None),
    "st_in_cp_abort": ("[calm]", None, None),
}


def line_json(k, v):
    d = {"speaker": v[0], "tags": v[1], "ja": v[3], "en": v[2]}
    if k not in V4:
        d["unvoiced"] = True
        return d
    tag, say, salt = V4[k]
    d["v4_tag"] = tag
    if say:
        d["v4_say"] = say
    if salt:
        d["salt"] = salt
    return d


def save(p, d):
    p = os.path.join(ROOT, p)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w", encoding="utf-8", newline="\n") as f:
        json.dump(d, f, ensure_ascii=False, indent=1)
        f.write("\n")


def start(vid):
    """The way up: off the pad (or out of the FARP) and along the south road to the city's gate, 2.4 km short of its middle."""
    pad = vid == "pad"
    return {
        "stage": "start", "id": vid, "name": "FORWARD PAD" if pad else "FORWARD FARP",
        "about": "Stage 1, THE WAY UP: from the %s up the south road to the city, low; no BETA south of it. The north stream is already on its way in (the director's \"early\")." % ("forward pad 13 km south" if pad else "FARP by the south road, the short run"),
        "intro": "board" if pad else "boot", "service": {"kind": "pad" if pad else "farp"}, "entry": {"mode": "ground"}, "exit": {"mode": "noe", "at": "role:city.gate"},
        "facts": [{"en": "START: THE SOUTH FORWARD PAD" if pad else "START: {farp_name}", "ja": "出撃：南前進発着場" if pad else "出撃：十川前進補給点", "when": "brief"}],
        "points": {"start": "role:start." + vid, "start_heading": "role:city.gate", "home": "role:start.pad"},
        "briefing": [{"title": "LAUNCH - FROM THE SOUTH" if pad else "LAUNCH - {farp_name}", "chip": 0, "cam": {"fit": ["role:start." + vid, "role:city.c"], "pad": 1200},
                      "do": [{"t": "route", "id": "deploy", "pts": ["role:start." + vid] + (["role:rtb.pad.out"] if pad else []) + ["role:city.gate", "role:city.crossing"], "flight": 4, "label": "UP THE SOUTH ROAD", "label_at": 1, "secs": 2.5, "keep": True}],
                      "en": ("You launch from the forward pad in the south and follow the road up to the city. " if pad else "You launch from the FARP on the south road, a few minutes short of the city. ") + "There are no BETA between here and there.",
                      "ja": ("南の前進発着場から発進し、街道沿いに市街へ向かう。" if pad else "南の街道沿いの前進補給点から発進する。市街まではすぐだ。") + "途中にBETAはいない。", "secs": 6.5}],
        "beats": [
            {"id": "start_" + vid, "objective": "STAND BY TO LAUNCH", "key": "WAIT FOR TAKA-1", "waypoint": "role:city.gate", "pilot": "wait", "lead": {"mode": "hold", "to": "start"},
             "cues": [[1.0 if pad else 4.2, "say", "st_in_cp_launch"], ["+0.3", "say", "st_in_01_launch"], ["+0.2", "say", "me_copy"], ["+0.3", "park", False]], "until": {"cues": 0.4, "t": 40.0}, "next": "start_%s_go" % vid},
            {"id": "start_%s_go" % vid, "objective": "GO NORTH TO KUNIHARA", "key": "FOLLOW TAKA-1 - UP THE SOUTH ROAD", "waypoint": "role:city.gate", "pilot": "follow", "director": "early",
             "start": "start", "start_heading": "start_heading", "lead": dict({"mode": "plan", "to": "role:city.gate", "speed": 145.0, "agl": 16.0, "end": "through"}, **({"via": ["role:rtb.pad.out"]} if pad else {})),
             "cues": [[0.0, "park", False], [9.0 if pad else 3.0, "say", "st_in_02_city"], ["+0.3", "say", "st_in_03_city"]] + ([["+3.0", "say", "st_in_01_ceiling"]] if pad else [["+0.8", "say", "st_in_01_ceiling"]]),
             "until": {"arrive": 450.0}, "next": "@next"},
        ],
    }


def city(vid, ways, quota):
    """The fight: one way in, then the next, the count running the whole time; the last fifth once the gap is closed."""
    two = {"east": ["st_in_cp_east", "st_in_01_two"], "west": ["st_in_cp_west", "st_in_01_two"]}
    # the count, split over the steps
    cuts = [0.3, 0.5] if len(ways) == 2 else [0.25, 0.25, 0.3]
    cuts = [int(round(quota * c / 10.0)) * 10 for c in cuts]
    cuts.append(quota - sum(cuts))
    ids = ["city_in"] + (["city_two"] if len(ways) == 2 else ["city_two", "city_three"]) + ["city_last"]
    pace = ["one"] + ["two_" + ways[1]] + (["three"] if len(ways) == 3 else []) + ["last_" + vid]
    beats, made = [], 0
    for k, bid in enumerate(ids):
        b = {"id": bid, "objective": "CLEAR KUNIHARA", "tally": [made, quota], "kills_all": True, "key": "KILL THE BETA IN THE CITY - STAY UNDER 100 M",
             "waypoint": "near:*", "near_c": "role:city.c", "near_r": 1900.0, "plan_label": "NEAREST PACK", "pilot": "fight", "director": pace[k],
             "start": "role:city.gate" if k == 0 else "role:city.crossing", "start_heading": "role:city.c" if k == 0 else [-250, 420],
             "lead": {"mode": "plan", "to": "@waypoint", "speed": 110.0, "agl": 14.0, "end": "post"}}
        if k == 0:
            b["cues"] = [[0.3, "say", "st_in_01_in"], ["+4.0", "say", "st_in_cp_north"], [24.0, "advance", "city", "flight", 10.0]]
        elif bid == "city_two":
            b["cues"] = [[0.0, "reveal", "SECOND STREAM: " + NAME[ways[1]]], [0.5, "urgent", two[ways[1]][0]], ["+0.4", "say", two[ways[1]][1]],
                         [40.0, "supply_drop", "flight", 2, {"delay": 4.0}]]
        elif bid == "city_three":
            b["cues"] = [[0.0, "reveal", "THIRD STREAM: " + NAME[ways[2]]], [0.5, "urgent", "st_in_cp_third"], ["+0.4", "say", "st_in_02_three"], ["+0.2", "say", "st_in_01_three"]]
        else:
            b["cues"] = [[0.0, "reveal", "THE GAP IS CLOSED - FINISH THEM"], [0.5, "urgent", "st_in_cp_closed"], ["+0.4", "say", "st_in_01_closed"]]
        b["until"] = {"kills": cuts[k]}
        b["next"] = ids[k + 1] if k + 1 < len(ids) else "city_done"
        beats.append(b)
        made += cuts[k]
    beats.append({"id": "city_done", "objective": "KUNIHARA IS CLEAR - FORM UP", "key": "FOLLOW TAKA-1 - SOUTH", "waypoint": "role:city.gate", "pilot": "follow", "start": "role:city.crossing",
                  "start_heading": "role:city.gate", "lead": {"mode": "plan", "to": "role:city.gate", "speed": 140.0, "agl": 30.0, "end": "through"},
                  "cues": [[0.0, "hunt_done"], [0.2, "reveal", "COUNT MADE: {:,} BETA KILLED".format(quota)], ["+0.3", "urgent", "st_in_cp_done"], ["+0.5", "say", "st_in_03_done"]],
                  "until": {"cues": 0.3, "t": 45.0}, "next": "@next"})
    num_en = {1500: "fifteen hundred", 1800: "eighteen hundred"}[quota]
    num_ja = {1500: "千五百体", 1800: "千八百体"}[quota]
    n_en, n_ja = {2: ("two directions", "二方向"), 3: ("three directions", "三方向")}[len(ways)]
    arrows = [{"t": "route", "id": "in_" + w, "pts": ["role:city.streams.%s.from" % w, "role:city.streams.%s.at" % w], "col": "red", "dashed": True, "label": NAME[w], "label_at": 0, "delay": 0.6 + 1.2 * i, "secs": 1.4, "keep": True}
              for i, w in enumerate(ways)]
    return {
        "stage": "city", "id": vid, "name": "THE CITY: " + ", ".join(w.upper() for w in ways), "threat": len(ways) - 1,
        "about": "Stage 2, THE FIGHT IN KUNIHARA: the streams by %s, in that order; %d kills." % (", ".join(NAME[w] for w in ways), quota),
        "entry": {"mode": "any"}, "exit": {"mode": "noe", "at": "role:city.gate"},
        "facts": [{"en": "BETA COMING IN FROM %s" % n_en.upper(), "ja": "BETA接近方向：" + n_ja, "when": "brief"}],
        "briefing": [
            {"title": "THEY'LL COME FROM %s" % n_en.upper(), "chip": 1, "cam": {"fit": ["role:city.streams.%s.from" % w for w in ways] + ["role:city.c"], "pad": 700}, "params": ["BETA"], "do": arrows,
             "en": "They aren't moving as one mass. They follow the low ground between the hills, so they'll reach the city in streams, from %s." % n_en,
             "ja": "敵は一つの塊では動いていない。丘の間の低い土地を伝ってくる。市街には%sから、列をなして入ってくるはずだ。" % n_ja, "secs": 8.0},
            {"title": "CLEAR THE CITY: {:,} KILLS".format(quota), "chip": 1, "cam": ["role:city.c", 4200],
             "do": [{"t": "objective", "id": "kill", "at": "role:city.c", "r": 1250, "label": "KUNIHARA: {:,} KILLS".format(quota)}],
             "en": "Meet them in the city. The streets there are very wide, so you'll have room to move. Kill %s of them, and there won't be enough left to go any further south." % num_en,
             "ja": "市街で迎え撃て。あの街は道が広い、動く余裕は十分ある。%s倒せば、これ以上南へ進む力は残らない。" % num_ja, "secs": 8.5}],
        "params": [["BETA", "Tank-class mostly, some Grappler-class and Destroyer-class. No Laser-class: the standing 100 m ceiling only"]],
        "beats": beats,
        "resupply": {"drop": {"rounds": 2, "delay": 6.0, "battery": "role:battery.guns", "sigma": 60.0, "wild": 0.1, "fail": 0.05},
                     "request": {"max": 1, "min_t": 60.0, "delay": 8.0, "rounds": 2, "sigma": 60.0, "wild": 0.1, "fail": 0.05, "torn": 0.1, "chute_agl": 300.0, "battery": "role:battery.guns", "pack": ""}},
    }


def rtb():
    def home(bid, obj, key, cues, until=None, nxt=None):
        b = {"id": bid, "objective": obj, "key": key, "waypoint": "home", "pilot": "follow", "start": "@prev_exit", "start_heading": "home",
             "lead": {"mode": "plan", "to": "home", "via": ["role:rtb.this.back"], "speed": 140.0, "agl": 14.0, "end": "land"}, "cues": cues}
        if until:
            b["until"], b["next"] = until, nxt
        return b
    skip = "FOLLOW TAKA-1 - F: FORMATION LOCK - BACKSPACE: SKIP TO THE DEBRIEF"
    return {"stage": "rtb", "id": "home", "name": "RTB", "about": "Home to the forward pad down the south road (the debrief's wind-down). rtb_abort: out of fuel, out of rounds or ordered out before the count.",
            "entry": {"mode": "any"}, "exit": {"mode": "any"},
            "beats": [home("rtb_home", "RTB", skip, [[0.0, "supply_watch", False], [0.0, "winddown", 30.0, 45.0], [1.0, "say", "st_sj_01_rtb"]], {"winddown": True, "t": 90.0}, "rtb_end"),
                      home("rtb_end", "RTB", "FOLLOW TAKA-1", [[0.0, "end_sortie", 1.0]]),
                      home("rtb_abort", "ABORT - RTB", "FOLLOW TAKA-1, HOME - BACKSPACE: SKIP TO THE DEBRIEF",
                           [[0.0, "supply_watch", False], [0.0, "mark_end", "X"], [0.0, "winddown", 30.0, 45.0], [0.5, "urgent", "st_in_cp_abort"], ["+0.3", "say", "st_in_03_abort"]], {"winddown": True, "t": 90.0}, "rtb_end")]}


def paces(g):
    """A grade's paces: which ways are open in each step, how thick."""
    out = {}

    def add(pid, ways, every, k):
        out[pid] = {"first": 0.0, "waves": 0, "spread": 140.0, "arrive": [2000.0, 2600.0], "stream": {"lanes": ways, "every": every, "max_total": int(g["max"] * k)}}
    add("early", ["north"], [9.0, 12.0], 0.8)
    add("one", ["north"], g["every"], 0.85)
    for w in ("east", "west"):
        add("two_" + w, ["north", w], g["every"], 1.0)
    add("three", ["north", "east", "west"], g["every"], 1.0)
    for vid, ways, _q in WAYS:
        add("last_" + vid, ways, [g["every"][0] * 1.8, g["every"][1] * 1.8], 0.7)
    return out


def formations():
    """Already in the city as the flight gets there: a thin layer over the north half and packs on the avenues (BEACHHEAD's spread)."""
    f = []
    for at, rx, rz, n in (([-450, 900], 620.0, 430.0, 95), ([650, 800], 620.0, 430.0, 95), ([150, 1650], 800.0, 400.0, 90)):
        f.append({"group": "city", "at": at, "rx": rx, "rz": rz, "count": n, "drift": 0.0, "mix": dict(MIX)})
    for at, n in (([-60, 520], 62), ([520, 1080], 56), ([-620, 1380], 58), ([1010, 1420], 50), ([60, 1330], 54)):
        f.append({"group": "city", "at": at, "rx": 115.0, "rz": 90.0, "count": n, "drift": 0.0, "mix": {"tank": 0.76, "grappler": 0.15, "warrior": 0.06, "destroyer": 0.03}})
    return f


def main():
    if os.path.isdir(OUT):
        shutil.rmtree(OUT)
    stages = [{"id": "start", "name": "THE WAY UP", "variants": ["pad", "farp"]}, {"id": "city", "name": "THE CITY", "variants": [w[0] for w in WAYS]}, {"id": "rtb", "name": "RTB", "variants": ["home"]}]
    grades = {"order": ["D", "C", "B", "A", "S"], "default": "C", "D": {"allowed": False, "why": "C is this sortie's easiest"}}
    for k, g in GRADES.items():
        grades[k] = {"allowed": True, "tier": g["tier"], "desc": g["desc"], "weights": {"start": g["start"], "city": g["ways"], "rtb": {"home": 1}},
                     "beta": {"count": g["count"], "speed": 1.0, "assault": 1.0}, "director": {"pace": paces(g)}}
    base = json.load(open(os.path.join(ROOT, "data", "sorties", "dogfight", "sortie.json"), encoding="utf-8"))
    roll = base["grade_roll"]
    roll["curve"] = [[0.0, {"C": 0.75, "B": 0.235, "A": 0.015, "S": 0.0}], [0.33, {"C": 0.52, "B": 0.38, "A": 0.1, "S": 0.0}],
                     [0.67, {"C": 0.28, "B": 0.45, "A": 0.23, "S": 0.04}], [1.0, {"C": 0.15, "B": 0.4, "A": 0.35, "S": 0.1}]]
    roll["_doc"] = "THE ROLLED GRADE (scripts/sortie_grade.gd; LASERJAGD's, docs/laserjagd_v2.md), its curve set easier: the Developer 2026-12-13, \"so it will be easier mission\"."
    save("data/sorties/%s/sortie.json" % TYPE, {
        "_doc": "INCURSION: KUNIHARA. GENERATED by tools/sortie/gen_incursion.py (edit that and re-run it). docs/missions/incursion_kunihara.md.",
        "id": TYPE, "stages": stages, "abort_stages": ["start", "city"],
        "objective": {"kind": "hold", "group": "city", "_doc": "Done when the count is made (the cue hunt_done)."},
        "generic_alias": {}, "weathers": {"clear": 5, "overcast": 3, "dusk": 2}, "weather_facts": {"dusk": {"en": "WEATHER: DUSK", "ja": "天候：夕暮れ"}},
        "tier_name": " - %s TIER", "grades": grades, "grade_roll": roll,
        "mission": {"zone": "kunihara", "weather": "clear", "player_wing": "TAKA", "generated_wing": True, "propellant_capacity": 100.0, "steps": ["THE WAY UP", "THE CITY", "HOME"],
                    "briefer": {"name": "COL. KUZE", "portrait": "hq"},
                    "params": [["FLIGHT", "Taka Flight and a second flight: eight TSF"], ["CEILING", "The standing 100 m. No Laser-class came through the gap"],
                               ["RESUPPLY", "One supply drop during the fight, and one more on call (radio)"], ["CHAFF", "1 load per pilot (Y)"]],
                    "formations": formations(),
                    "allies": [{"name": "battery_guns", "type": "spg", "count": 6, "at": "role:battery.guns", "face": 0.0, "spacing": 45.0, "orders": "silent"},
                               {"name": "city_tanks", "type": "mbt", "count": 4, "at": "role:city.south", "face": 0.0, "spacing": 34.0, "orders": "hold"},
                               {"name": "city_ifv", "type": "ifv", "count": 2, "at": "role:city.gate", "face": 0.0, "spacing": 34.0, "orders": "hold"}]},
        "front_life": {"_doc": "THE FRONT the BETA got past, 11 km north over the hills: gunfire, flares and tracers on the skyline (scripts/front_life.gd), nothing real.",
                       "line": "role:front.line", "front_dir": "role:front.front_dir", "c": "role:front.c", "batteries": 5, "rocket_sites": 3, "arty_k": 1.3},
        "story": {"title": "INCURSION: KUNIHARA", "flight_name": "TAKA", "debrief_title": "INCURSION: KUNIHARA", "player_label": "04", "sortie": True, "player_spot": [0.0, 0.0], "beta_speed": 1.0,
                  "radio_tail": 0.35, "queue_expire": 25.0, "death_debrief": 9.0, "flight": [],
                  "flight_slots": {"01": [0.0, 0.0, 0.0], "02": [-80.0, 0.0, 70.0], "03": [80.0, 0.0, 70.0]}, "flight_flanks": {"01": [0.0, 0.0, -40.0], "02": [-90.0, 0.0, 10.0], "03": [90.0, 0.0, 10.0]},
                  "follow": {"who": "01", "r": 650.0, "back_r": 300.0, "after": 5.0, "every": 10.0, "forgive": 45.0, "say": ["st_sj_01_form_a", "st_sj_01_form_b", "st_sj_01_form_c"]}},
        "director": {"_doc": "THE LANES (scripts/wave_director.gd): no waves, only streams, formation after formation down each open way in. Each grade's paces: early (the way up), one, two_*, three, last_*.",
                     "pool": 0, "cap": 5, "speed": 16.0, "dir": [0.0, -1.0], "line": "role:city.c", "hold": "role:city.c", "park": "role:nest.deep", "lanes": "role:city.streams", "lanes_to": "role:city.c", "roll_on": 2500.0,
                     "stream": {"pool": 24, "count": 62, "destroyers": 1, "rx": 170.0, "rz": 150.0, "mix": dict(MIX),
                                "mixes": [{"tank": 0.8, "grappler": 0.14, "warrior": 0.06}, {"tank": 0.7, "grappler": 0.22, "warrior": 0.08}, {"tank": 0.86, "grappler": 0.08, "warrior": 0.06}]}},
        "briefing_open": [
            {"title": "INCURSION: KUNIHARA", "cam": {"fit": ["role:front.c", "role:city.c"], "pad": 1500}, "params": ["FLIGHT"],
             "do": [{"t": "route", "id": "front", "pts": "role:front.line", "col": "cyan", "label": "{front_name}", "label_at": 2, "secs": 1.5, "keep": True},
                    {"t": "area", "id": "gap", "at": "role:front.c", "r": 900, "label": "THE GAP", "col": "red", "delay": 1.5, "keep": True}],
             "en": "Early this morning the BETA broke through part of the Kitamata line. The front is closing the gap now, but several thousand of them are already past it and moving south down the valley.",
             "ja": "今朝早く、BETAが北又防衛線の一部を突破した。前線は現在、突破口を塞ぎにかかっている。だが、すでに数千体が線を抜け、谷を南下中だ。", "secs": 9.0},
            {"title": "KUNIHARA IS IN THEIR WAY", "cam": ["role:city.c", 6500], "params": ["CEILING"],
             "do": [{"t": "mark", "at": "role:city.c", "kind": "base", "label": "{city_name}", "keep": True}],
             "en": "Kunihara is right in their path. The city was evacuated last week, so the only people left there are our own tank crews. No Laser-class came through, so you only have the usual ceiling to worry about. Stay under a hundred metres.",
             "ja": "その進路上に国原がある。住民は先週のうちに避難を終えている。残っているのは味方の戦車隊だけだ。突破した中にレーザー級はいない。高度制限は通常どおり、百メートル以下を守れ。", "secs": 10.0}],
        "briefing_close": [{"title": "RESUPPLY", "params": ["RESUPPLY", "CHAFF"], "en": "We'll send you a supply drop once the fighting's under way, and you can call for one more by radio. Good luck.",
                            "ja": "戦闘が始まったら補給コンテナを一度送る。無線で要請すれば、もう一度だけ追加できる。幸運を祈る。", "secs": 6.5}],
    })
    for v in ("pad", "farp"):
        save("data/sorties/%s/start_%s.json" % (TYPE, v), start(v))
    for vid, ways, quota in WAYS:
        save("data/sorties/%s/city_%s.json" % (TYPE, vid), city(vid, ways, quota))
    save("data/sorties/%s/rtb_home.json" % TYPE, rtb())
    ow = json.load(open(os.path.join(ROOT, "data", "sorties", "line_cull", "other_wing.json"), encoding="utf-8"))
    ow["_doc"] = "INCURSION: KUNIHARA's second flight (tools/sortie/gen_incursion.py): CULLING OPERATION: THE LINE's, on its station abreast of the player's flight the whole way."
    ow["formation"]["station"] = ow["formation"]["station_kill"] = [420.0, 0.0, 160.0]
    ow["formation"]["_horde_doc"] = "420 m out: two or three blocks over, the next avenue but one."
    save("data/sorties/%s/other_wing.json" % TYPE, ow)
    save("data/missions/incursion.json", {
        "id": "incursion", "name": "INCURSION: KUNIHARA", "board_art": "res://assets/board/incursion.png", "name_ja": "国原市街戦", "difficulty": "C", "difficulty_name": "MEDIUM", "simulation": False, "order": 3,
        "unreleased": True,  # (not in 0.7.3, the Developer 2026-12-13: "Leave it out"; off once its text is approved and recorded)
        "category": "sortie", "_doc": "INCURSION: KUNIHARA (the Developer 2026-12-13): BETA that got past the front, in streams from two or three directions, fought in the city to a kill count; no Laser-class. Written by tools/sortie/gen_incursion.py.",
        "sortie": TYPE, "zone": "kunihara", "zones": {"kunihara": 1}, "player_wing": "TAKA",
        "radio_alias": {"cp_down_four": ["cp_down_four_{flight}", "cp_down_four"], "signal_lost_04": ["signal_lost_04_{flight}", "signal_lost_04"], "grief_01a": ["grief_01b"]},
        "description": "BETA have broken through the front and they're heading south down the valley. Meet them in Kunihara, an evacuated city with wide streets. They'll come in from two or three directions. No Laser-class got through, so it's a good one for a newer pilot."})
    save("data/radio_lines_incursion.json", {
        "_doc": "INCURSION: KUNIHARA's lines (written by tools/sortie/gen_incursion.py: edit that and re-run it). CP's are recorded on eleven_v4 (its V4 table: v4_tag, v4_say, salt; audio/radio/<id>.wav). \"unvoiced\": written, not recorded yet (the flight's 01-03: the Developer decides those).",
        "lines": {k: line_json(k, v) for k, v in LINES.items()}})
    print("incursion: %d files, %d lines" % (len(os.listdir(OUT)), len(LINES)))


if __name__ == "__main__":
    main()
