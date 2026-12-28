"""Builds the news segments (data/cutscenes/news_<id>.json) from the script, the take and its split.

  python tools/news_segments.py [sound-inbox/news/take1]

Each segment: the anchor at her desk (assets/cutscenes/news/anchor*.png, her mouth on the read's lip track), the
ticker and clock, a lower third, and the story's pictures timed to the words they go with (the take's character
times: CUES below names the word each picture comes in on and goes out on). Any BETA picture is a censored box.
"""
import json
import sys

TAKE = sys.argv[1] if len(sys.argv) > 1 else "sound-inbox/news/take54"  # (the Japanese read on eleven_v4, the designed anchor voice, 2026-12-19; take11: the v3 Anchor (Akari) read of 2026-10-20)
A = "res://assets/cutscenes/news/"
LEAD = 0.6  # s of the anchor before she speaks
TAIL = 1.4

script = json.load(open("data/cutscenes/news/script.json", encoding="utf-8"))
take = json.load(open(TAKE + ".json", encoding="utf-8"))
lips = json.load(open("assets/cutscenes/news/vo/lips.json", encoding="utf-8"))
al = take["alignment"]
chars = "".join(al["characters"])
st = al["character_start_times_seconds"]
spans = {s["id"]: s for s in take["spans"]}

# Per segment: the lower third, and the pictures: [kind, image, from sentence n, to sentence n (None: the end), extra]
# (sentence numbers index data/cutscenes/news/subs.json; "box" over the shoulder, "full" the whole frame)
CUES = {
    "front": {"lower": ["WESTERN HONSHU: LINES HOLDING ON OKAYAMA FRONT", "Third day of heavy fighting  /  Evacuations continue"],
              "pics": [["box", "front_map.png", 3, 5, {"label": "OKAYAMA FRONT"}],
                       ["full", "front_battle.png", 5, 6, {}],
                       ["box", None, 6, 7, {"censored": True}],
                       ["full", "front_trains.png", 7, 9, {}],
                       ["box", "front_shelter.png", 9, None, {"label": "KOBE"}]]},
    "rlf": {"lower": ["ARSON AT UN RELIEF DEPOT, NAGOYA", "Refugee Liberation Front leaflets found at scene"],
            "pics": [["box", "rlf_depot.png", 1, 2, {"label": "NAGOYA"}],
                     ["full", "rlf_leaflet.png", 2, 3, {}],
                     ["full", "rlf_depot.png", 3, 4, {}],
                     ["full", "rlf_camp.png", 4, 6, {}],
                     ["box", "rlf_camp.png", 6, None, {"label": "NAGOYA"}]]},
    "cat": {"lower": ["SHIZUOKA: CAT NAMED HONORARY STATIONMASTER", "Kanaya Station"],
            "pics": [["box", "cat.png", 1, 2, {"label": "KANAYA STN."}],
                     ["full", "cat_platform.png", 2, 3, {}],
                     ["full", "cat.png", 3, 4, {}],
                     ["full", "cat_platform.png", 4, 5, {}],
                     ["box", "cat.png", 5, None, {"label": "KANAYA STN."}]]},
    "ministry": {"lower": None, "card": "ministry.png",
                 "pics": [["full", "ministry_cadets.png", 1, 3, {}],
                          ["full", "ministry_papers.png", 3, 5, {}]]},
    "kashgar": {"lower": ["25 YEARS SINCE KASHGAR", "Minute's silence at noon on Sunday"],
                "pics": [["box", "kashgar_archive.png", 0, 1, {"label": "KASHGAR, 1973"}],
                         ["full", "kashgar_archive.png", 1, 3, {}],
                         ["full", "kashgar.png", 3, 4, {}],
                         ["full", "kashgar_ota.png", 4, 6, {}],
                         ["box", "kashgar.png", 6, None, {"label": "HIBIYA PARK"}]]},
}
SUBS = json.load(open("data/cutscenes/news/subs.json", encoding="utf-8"))


def word_t(sid, word):
    """The time (s into the segment's own piece) the word starts, from the take's character times."""
    sp = spans[sid]
    if isinstance(word, int):
        word = SUBS[sid][word][0]
    i = chars.find(word, sp["start"], sp["end"])
    if i < 0:
        raise SystemExit("%s: no '%s'" % (sid, word))
    return st[i] - st[sp["start"]] + 0.15


def one(o):
    return json.dumps(o, separators=(", ", ": "), ensure_ascii=False)


for seg in script["segments"]:
    sid = seg["id"]
    secs = float(lips[sid]["secs"])
    L = round(LEAD + secs + TAIL, 2)
    vt = LEAD
    c = CUES[sid]
    ev = []
    if c.get("card"):
        ev.append({"t": 0.0, "do": "cg", "dur": L, "image": A + c["card"], "from": [1.0, 0.5, 0.5], "to": [1.0, 0.5, 0.5], "fit": True})
    else:
        ev.append({"t": 0.0, "do": "anchor", "dur": L, "base": A + "anchor.png", "talk": A + "anchor_talk.png", "blink": A + "anchor_blink.png",
                   "lip_t": vt, "lips": lips[sid]["lips"], "from": [1.0, 0.5, 0.5], "to": [1.04, 0.56, 0.45]})
    ev.append({"t": vt, "do": "voice", "voice": A + "vo/%s.ogg" % sid, "secs": secs})
    for kind, img, w0, w1, extra in c["pics"]:
        t0 = round(vt + word_t(sid, w0) - 0.2, 2)
        t1 = round(vt + word_t(sid, w1) - 0.2, 2) if w1 is not None else round(L - 0.3, 2)
        if kind == "full" and c.get("card"):
            e = {"t": t0, "do": "cg", "dur": round(t1 - t0, 2), "image": A + img, "from": [1.0, 0.5, 0.5], "to": [1.1, 0.5, 0.48], "fade": 0.3, "fade_out": 0.3}
        elif kind == "box":
            e = {"t": t0, "do": "box", "dur": round(t1 - t0, 2), "rect": [0.05, 0.12, 0.4, 0.42]}
            if img:
                e["image"] = A + img
            e.update(extra)
        else:
            e = {"t": t0, "do": "cg", "dur": round(t1 - t0, 2), "image": A + img, "from": [1.0, 0.5, 0.5], "to": [1.12, 0.5, 0.48], "fade": 0.12, "fade_out": 0.12}
        ev.append(e)
    # English subtitles, a sentence each, on as she starts it, off as the next starts
    ss = SUBS[sid]
    for n, (ja, en) in enumerate(ss):
        a0 = round(vt + word_t(sid, n) - 0.15, 2)
        a1 = round(vt + word_t(sid, n + 1) - 0.25, 2) if n + 1 < len(ss) else round(vt + secs, 2)
        ev.append({"t": a0, "do": "sub", "text": en, "secs": round(a1 - a0, 2)})
    if c.get("lower"):
        ev.append({"t": 1.2, "do": "lower", "dur": 7.5, "title": c["lower"][0], "sub": c["lower"][1]})
    if not c.get("card"):
        ev.append({"t": 0.0, "do": "ticker", "dur": L, "items": script["ticker"], "clock": "19:%02d" % (2 + 6 * [s["id"] for s in script["segments"]].index(sid)), "speed": 120})
    ev.sort(key=lambda e: e["t"])
    d = {"title": "Teito News at Seven: %s" % sid, "about": "The lounge TV's news (data/cutscenes/news/script.json): the %s segment." % sid,
         "zone": "asagiri", "origin": [0, 0], "length": L, "fps": 30, "filter": "broadcast", "tv_filter": "broadcast", "tod": "day",
         "studio": True, "props": False, "news": True}
    out = ["{"] + [" %s: %s," % (json.dumps(k), one(v)) for k, v in d.items()]
    out.append(' "actors": [],')
    out.append(' "events": [')
    out += ["  " + one(e) + ("," if j < len(ev) - 1 else "") for j, e in enumerate(ev)]
    out.append(" ],")
    out.append(' "camera": []')
    out.append("}")
    txt = "\n".join(out) + "\n"
    json.loads(txt)
    open("data/cutscenes/news_%s.json" % sid, "w", encoding="utf-8").write(txt)
    print("news_%s: %.1f s, %d events" % (sid, L, len(ev)))
