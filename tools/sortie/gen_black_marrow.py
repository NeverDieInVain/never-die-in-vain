# -*- coding: utf-8 -*-
"""BLACK MARROW's words (tools/sortie/black_marrow_script.py) into the game's data, and its running order into its sortie.
Run again after changing the script: it replaces its own (bm_*) lines and touches nobody else's.
  python tools/sortie/gen_black_marrow.py [root]
Then the voices: docs/voices.md, "BLACK MARROW"."""
import json, os, re, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import black_marrow_script as S
ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "../..")
J = lambda o: json.dumps(o, ensure_ascii=False)


def read(f):
    t = open(os.path.join(ROOT, f), encoding="utf8", newline="").read()
    return t.replace("\r\n", "\n"), "\r\n" in t


def write(f, t, crlf=False):
    json.loads(t)
    with open(os.path.join(ROOT, f), "w", encoding="utf8", newline="") as h:
        h.write(t.replace("\n", "\r\n") if crlf else t)


def after(t, anchor, new):  # new text after the JSON value that starts at anchor
    a = [m.end() for m in re.finditer(anchor, t)]
    assert len(a) == 1, (anchor, len(a))
    _, n = json.JSONDecoder().raw_decode(t[a[0]:])
    return t[:a[0] + n] + new + t[a[0] + n:]


# --- the radio (CP, HALBERD-1)
lines = {}
for l in S.RADIO:
    e = {"speaker": l[1], "tags": l[2], "ja": l[3], "en": l[4], "v4_tag": l[2]}
    if l[0] in S.SAY:
        e["v4_say"] = S.SAY[l[0]]
    if l[1] == "OD":
        e["v4_loud"] = True
    lines[l[0]] = e
write("data/radio_lines_marrow.json", '{\n "_doc": %s,\n "lines": {\n%s\n }\n}\n' % (
    J("BLACK MARROW's radio (written by tools/sortie/gen_black_marrow.py from black_marrow_script.py; when each plays: the sortie's \"tunnels\" words and drop_radio). HALBERD-1 speaks English."),
    ",\n".join("  %s: %s" % (J(k), J(v)) for k, v in lines.items())))

# --- the pilots' own lines
t, crlf = read("data/pilot_pool.json")
t = re.sub(r'\n[ \t]*"bm_[^"\n]*": \{[^{}]*\}(,)?', lambda m: "" if m.group(1) else "@@", t).replace(",@@", "").replace("@@", "")
new = "".join(",\n  %s: %s" % (J("%s.%s" % (slot, v)), J({"tags": p[0], "voice": v, "ja": p[1], "en": p[2], "v4_tag": p[0], "v4_loud": p[0] == "[shouting]"}))
              for slot, ps in S.PILOTS.items() for v, p in zip(S.VOICES, ps))
t = after(t, r'"hive_surge\.tsf_f8": ', new)
t = after(t, r'"hive_surge_0\{n\}": ', "".join(',\n  "%s_0{n}": {"cat": "%s"}' % (s, s) for s in S.PILOTS))
write("data/pilot_pool.json", t, crlf)

# --- the briefing
t, crlf = read("data/briefing_lines.json")
t = re.sub(r',\n  \{"id": "bm_b_[^\n]*?\}(?=,?\n)', "", t)
t = after(t, r'(?=\{"id": "welcome_lead")', "".join(",\n  " + J({"id": l[0], "speaker": l[1], "tags": l[2], "ja": l[3], "en": l[4], "say": S.SAY.get(l[0], l[3])}) for l in S.BRIEF))
write("data/briefing_lines.json", t, crlf)

# --- the sortie
t, crlf = read("data/sorties/black_marrow/sortie.json")
d = json.loads(t)
d["mission"]["orbital_drop"] = True
d["mission"]["briefer"] = {"name": "COL. KUZE", "portrait": "hq"}
d["mission"]["tunnels"].update({"end_s": 28.0, "far": S.FAR, "words": S.WORDS})
d["mission"]["params"] = S.PARAMS
d["story"]["drop_radio"] = S.DROP
d["briefing_open"] = S.BRIEFING
write("data/sorties/black_marrow/sortie.json", json.dumps(d, ensure_ascii=False, indent=1) + "\n", crlf)
print("%d briefing, %d radio, %d pilot lines" % (len(S.BRIEF), len(S.RADIO), sum(len(p) for p in S.PILOTS.values())))
