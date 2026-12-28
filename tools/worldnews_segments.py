"""Builds BWS World News (data/cutscenes/worldnews_<id>.json), the lounge TV's channel 5, from the script, the take
and its split.

  python tools/voice/news_split.py sound-inbox/worldnews/take2 --out assets/cutscenes/worldnews/vo
  python tools/worldnews_segments.py [sound-inbox/worldnews/take2]

The British World Service's international news from London, read in English by Clare Whitfield
(data/cutscenes/worldnews/script.json). As Teito News (tools/news_segments.py): the anchor at her desk
(assets/cutscenes/worldnews/anchor*.png: tools/news_anchor_frames.py), her mouth on the read's lip track, the ticker
(no clock bug: her studio has a wall clock), a lower third, and the story's pictures timed to the sentences they go
with (the take's character times). The subtitles are the read itself, a sentence a line, a long one cut at its
commas (one line: CutscenePanels). Pictures of the fighting are a restricted box (civilians are never shown the
BETA). The channel's own colour and wording: STYLE, WITHHELD.
"""
import json
import re
import sys

TAKE = sys.argv[1] if len(sys.argv) > 1 else "sound-inbox/worldnews/take2"  # (eleven_v4, Claude Actors - BWS Anchor Clare Whitfield, 2026-12-19)
A = "res://assets/cutscenes/worldnews/"
LEAD = 0.6  # s of the anchor before she speaks
TAIL = 1.4
STYLE = {"col": "#7c1d3f"}  # (BWS burgundy: the lower third, the box labels and the ticker's tag; Teito News is red)
WITHHELD = ["PICTURES RESTRICTED", "DEFENCE ADVISORY NOTICE", "BRITISH WORLD SERVICE"]

script = json.load(open("data/cutscenes/worldnews/script.json", encoding="utf-8"))
take = json.load(open(TAKE + ".json", encoding="utf-8"))
lips = json.load(open("assets/cutscenes/worldnews/vo/lips.json", encoding="utf-8"))
al = take["alignment"]
chars = "".join(al["characters"])
st = al["character_start_times_seconds"]
spans = {s["id"]: s for s in take["spans"]}


def sentences(text):
    return re.split(r"(?<=[.?!])\s+(?=[A-Z])", text.strip())


SENT = {s["id"]: sentences(s["text"]) for s in script["segments"]}

# Per segment: the lower thirds [title, sub, from (a sentence number or a phrase in the read)], and the pictures
# [kind, image, from, to (None: the end), extra] ("box" over the shoulder, "full" the whole frame; a box with no
# image is restricted)
CUES = {
    "japan": {"lower": [["CLARE WHITFIELD", "World News  /  London", 0],
                        ["JAPAN: HEAVY FIGHTING AROUND OKAYAMA", "Evacuation orders extended further east", 2]],
              "pics": [["box", None, 2, 3, {}],
                       ["box", "japan_map.png", 3, 4, {"label": "JAPAN"}],
                       ["full", "japan_un.png", 4, 5, {}],
                       ["full", "japan_ships.png", 5, 6, {}],
                       ["box", "japan_un.png", 6, None, {"label": "UN, NEW YORK"}]]},
    "channel": {"lower": [["CHANNEL COAST: QUIETEST WEEK SINCE APRIL", "European units dug in with British Army in Kent and Sussex", 0]],
                "pics": [["box", "channel_coast.png", 0, 1, {"label": "FOLKESTONE"}],
                         ["full", "channel_coast.png", 1, "the refugee camps", {}],
                         ["full", "channel_camp.png", "the refugee camps", 4, {}],
                         ["box", "channel_camp.png", 4, None, {"label": "SCOTLAND"}]]},
    "suez": {"lower": [["SUEZ LINE: HEAVY ATTACK BEATEN BACK", "Food running short in Nile refugee camps", 0]],
             "pics": [["box", None, 0, 1, {}],
                      ["full", "suez_briefing.png", 1, 3, {}],
                      ["full", "suez_camp.png", 3, 4, {}],
                      ["box", "suez_camp.png", 4, None, {"label": "CAIRO"}]]},
    "australia": {"lower": [["AUSTRALIA TO TAKE 20,000 MORE REFUGEES", "First ships due in Brisbane next month", 0]],
                  "pics": [["box", "australia_ship.png", 0, 1, {"label": "BRISBANE"}],
                           ["full", "australia_ship.png", 1, 2, {}],
                           ["full", "australia_farm.png", 2, 4, {}],
                           ["box", "australia_farm.png", 4, None, {"label": "QUEENSLAND"}]]},
    "kew": {"lower": [["KEW GARDENS: A ROSE FROM NORMANDY", "Grown from seeds carried in a tea tin", 0]],
            "pics": [["box", "kew_palmhouse.png", 0, 1, {"label": "KEW GARDENS"}],
                     ["full", "kew_rose.png", 1, 3, {}],
                     ["full", "kew_odette.png", 3, 5, {}],
                     ["box", "kew_rose.png", 5, None, {"label": "KEW GARDENS"}]]},
}


def word_t(sid, word, after=0):
    """The time (s into the segment's own piece) a sentence (by number) or phrase starts, from the take's character
    times; a phrase is looked for from character `after` of the segment on."""
    sp = spans[sid]
    if isinstance(word, int):
        word = SENT[sid][word]
    i = chars.find(word, sp["start"] + after, sp["end"])
    if i < 0:
        raise SystemExit("%s: no '%s'" % (sid, word))
    return st[i] - st[sp["start"]] + 0.15, i - sp["start"]


SUB_MAX = 72  # characters: the cutscene's subtitle is one line (CutscenePanels), about this many fit at 26 px


def pieces(sentence):
    """A sentence as one-line subtitles: its clauses (split at commas) joined while they fit SUB_MAX, and a piece
    still too long split at the space nearest its middle."""
    parts = []
    for c in [c + "," for c in sentence.split(", ")[:-1]] + [sentence.split(", ")[-1]]:
        if parts and len(parts[-1]) + 1 + len(c) <= SUB_MAX:
            parts[-1] += " " + c
        else:
            parts.append(c)
    out = []
    while parts:
        p = parts.pop(0)
        if len(p) <= SUB_MAX:
            out.append(p)
            continue
        mid = len(p) // 2
        cut = min((i for i, ch in enumerate(p) if ch == " "), key=lambda i: abs(i - mid))
        parts[:0] = [p[:cut], p[cut + 1:]]
    return out


def one(o):
    return json.dumps(o, separators=(", ", ": "), ensure_ascii=False)


for seg in script["segments"]:
    sid = seg["id"]
    secs = float(lips[sid]["secs"])
    L = round(LEAD + secs + TAIL, 2)
    vt = LEAD
    c = CUES[sid]
    ev = [{"t": 0.0, "do": "anchor", "dur": L, "base": A + "anchor.png", "talk": A + "anchor_talk.png", "blink": A + "anchor_blink.png",
           "lip_t": vt, "lips": lips[sid]["lips"], "from": [1.0, 0.5, 0.5], "to": [1.05, 0.6, 0.42]},
          {"t": vt, "do": "voice", "voice": A + "vo/%s.ogg" % sid, "secs": secs}]
    for kind, img, w0, w1, extra in c["pics"]:
        t0 = round(vt + word_t(sid, w0)[0] - 0.2, 2)
        t1 = round(vt + word_t(sid, w1)[0] - 0.2, 2) if w1 is not None else round(L - 0.3, 2)
        if kind == "box":
            e = {"t": t0, "do": "box", "dur": round(t1 - t0, 2), "rect": [0.05, 0.12, 0.4, 0.42]}
            if img:
                e["image"] = A + img
                e["col"] = STYLE["col"]
            else:
                e["censored"] = True
                e["withheld"] = WITHHELD
            e.update(extra)
        else:
            e = {"t": t0, "do": "cg", "dur": round(t1 - t0, 2), "image": A + img, "from": [1.0, 0.5, 0.5], "to": [1.12, 0.5, 0.48], "fade": 0.12, "fade_out": 0.12}
        ev.append(e)
    # Subtitles as she reads them, a sentence or a piece of one each, on as she starts it, off as the next starts
    ps = [p for s in SENT[sid] for p in pieces(s)]
    at = 0
    times = []
    for p in ps:
        t, at = word_t(sid, p, at)
        times.append(t)
    for n, en in enumerate(ps):
        a0 = round(vt + times[n] - 0.15, 2)
        a1 = round(vt + times[n + 1] - 0.25, 2) if n + 1 < len(ps) else round(vt + secs, 2)
        ev.append({"t": a0, "do": "sub", "text": en, "secs": round(a1 - a0, 2)})
    lw = c["lower"]
    for j, (title, sub, w) in enumerate(lw):
        t0 = 1.2 if w == 0 else round(vt + word_t(sid, w)[0] - 0.1, 2)
        nxt = round(vt + word_t(sid, lw[j + 1][2])[0] - 0.4, 2) if j + 1 < len(lw) else None
        dur = round(min(7.5, nxt - t0) if nxt else 7.5, 2)
        ev.append({"t": t0, "do": "lower", "dur": dur, "title": title, "sub": sub, "col": STYLE["col"]})
    # (no clock bug: the studio's own wall clock is in the picture where it would go)
    ev.append({"t": 0.0, "do": "ticker", "dur": L, "items": script["ticker"], "speed": 120, "tag": "BWS", "col": STYLE["col"]})
    ev.sort(key=lambda e: e["t"])
    d = {"title": "BWS World News: %s" % sid, "about": "The lounge TV's channel 5 (data/cutscenes/worldnews/script.json): the %s story." % sid,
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
    open("data/cutscenes/worldnews_%s.json" % sid, "w", encoding="utf-8").write(txt)
    print("worldnews_%s: %.1f s, %d events, %d subtitles (longest %d)" % (sid, L, len(ev), len(ps), max(map(len, ps))))
