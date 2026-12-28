"""Trailer v12: the drop's battle cry auditions (docs/trailer_plan_v12.md). The Developer on v11: "we did try a line out
once. Try 'ALL UNITS, OPEN FIIIIRE' from whoever can voice act it the best, throat-ripping scream."
Writes tools/trailer/scream_v12.json for record.mjs: the existing character voices (data/voice_sheets.json, plus
the frog ace's), two writings each, English, eleven_v3, stability 0 (the scream tier's most expressive end), clean.
    python tools/trailer/scream_v12_build.py
    node tools/trailer/record.mjs tools/trailer/scream_v12.json <dir> --takes 4
Then tools/trailer/scream_qc.py (shape) and tools/trailer/scream_judge.mjs (speech-to-text + Gemini)."""
import json

CAST = [  # (key, character, ElevenLabs voice, she/he)
    ("ku", "Capt. Kurenai", "Matilda", "her"),
    ("cp", "CP (the control officer)", "Lily", "her"),
    ("bl", "the strike lead", "Army (Oba)", "his"),
    ("hq", "Col. Kuze", "Kuze (Masafumi)", "his"),
    ("z1", "Kagari (Zero-1)", "Bella", "her"),
    ("z2", "Tsukikage (Zero-2)", "Jessica", "her"),
    ("z3", "Hayabusa (Zero-3)", "Laura", "her"),
    ("s1", "1st Lt. Tachibana (Hotaru-1)", "Tachibana (Designed)", "her"),
    ("h4", "2nd Lt. Kirishima (Hotaru-4)", "Pilot (Daisuke)", "his"),
    ("ln", "the Nakamura Line's officer", "Army (Ryusei)", "his"),
    ("pv", "the line infantry", "Army (Goro)", "his"),
    ("ace", "Ace (the frog ace)", "Ace (Designed)", "his"),
]
WRITINGS = {
    # a: one run, the last word torn open
    "a": ("[screaming at the top of {p} lungs] [battle cry] [furious] [throat-tearing] [maximum exertion]",
          "ALL UNITS, OPEN FIIIIIIIRE!!!"),
    # b: two hits, the order barked, then the roar
    "b": ("[roaring] [raw, desperate war cry] [shouting with everything {p} has] [voice cracking]",
          "ALL UNITS!! OPEN FIIIIIIIIIIRE!!!"),
}
lines = []
for key, who, voice, p in CAST:
    for w, (tags, say) in WRITINGS.items():
        lines.append({"id": "scream12_%s_%s" % (key, w), "who": who, "voice": voice, "chain": "clean", "lang": "en",
                      "settings": {"stability": 0.0, "similarity_boost": 0.7},
                      "tags": tags.format(p=p), "say": say, "ja": say})
json.dump({"_doc": "Trailer v12 drop scream auditions (built by scream_v12_build.py; docs/trailer_plan_v12.md).",
           "voices": {}, "lines": lines},
          open("tools/trailer/scream_v12.json", "w", encoding="utf8", newline="\n"), indent=1, ensure_ascii=False)
print(len(lines), "lines")

# Round 2 (the five best voices of round 1 on Gemini's averages, plus Tsukikage): rawer writings, a ragged tear asked for
# outright; and eleven_multilingual_v2 (no tags; style 1.0) as a second engine. -> tools/trailer/scream_v12b.json
R2 = ["ace", "ln", "hq", "pv", "bl", "z2"]
W2 = {
    "c": ("[hoarse, ragged screaming] [voice shredding from the strain] [desperate fury] [last stand]", "ALL UNITS - OPEN FIIIIIIRE!!!", None),
    "d": ("[screams at the top of {p} lungs, voice cracking]", "ALL UNITS, OPEN FIIIIRE!!! [screaming]", None),
    "e": ("", "ALL UNITS, OPEN FIIIIIIIRE!!!", {"model": "eleven_multilingual_v2", "settings": {"stability": 0.25, "similarity_boost": 0.7, "style": 1.0}}),
}
lines2 = []
for key, who, voice, p in CAST:
    if key not in R2:
        continue
    for w, (tags, say, eng) in W2.items():
        l = {"id": "scream12_%s_%s" % (key, w), "who": who, "voice": voice, "chain": "clean", "lang": "en",
             "settings": {"stability": 0.0, "similarity_boost": 0.7}, "tags": tags.format(p=p), "say": say, "ja": say}
        if eng:
            l["model"] = eng["model"]
            l["settings"] = eng["settings"]
            l.pop("lang")
        lines2.append(l)
json.dump({"_doc": "Trailer v12 drop scream auditions, round 2 (scream_v12_build.py; docs/trailer_plan_v12.md).",
           "voices": {}, "lines": lines2},
          open("tools/trailer/scream_v12b.json", "w", encoding="utf8", newline="\n"), indent=1, ensure_ascii=False)
print(len(lines2), "round 2 lines")

# Round JA (the Developer: "why was ALL UNITS OPEN FIRE done in English when literally no other line is in English?"):
# the line in Japanese, as every radio line is (eleven_v3, Japanese text, language ja, the game's own v3 tags), the
# subtitle staying "ALL UNITS - OPEN FIIIIRE!". A hard cap of 15 generations: Ace (round 1-2's winner) 5 + 3 takes,
# Col. Kuze and the Nakamura Line's officer 3 each (14). -> tools/trailer/scream_v12_ja.json; record each id with its
# own --takes (record.mjs <json> <dir> --takes N <id>).
JA_TAGS = "[screaming at the top of {p} lungs] [battle cry] [furious] [voice tearing]"
JA = [  # (key, line key, say, takes)
    ("ace", "ute", "全機、撃てぇぇぇーーっ！", 5),
    ("ace", "shageki", "全機、射撃開始ーーっ！", 3),
    ("hq", "ute", "全機、撃てぇぇぇーーっ！", 3),
    ("ln", "ute", "全機、撃てぇぇぇーーっ！", 3),
]
cast = {c[0]: c for c in CAST}
lines_ja = []
for key, lk, say, n in JA:
    _, who, voice, p = cast[key]
    lines_ja.append({"id": "scream12ja_%s_%s" % (key, lk), "who": who, "voice": voice, "chain": "clean", "lang": "ja",
                     "settings": {"stability": 0.0, "similarity_boost": 0.7}, "tags": JA_TAGS.format(p=p),
                     "say": say, "ja": say, "takes": n})
json.dump({"_doc": "Trailer v12 drop scream, in Japanese (scream_v12_build.py; docs/trailer_plan_v12.md). 'takes': the takes "
                   "recorded per line (14 generations in all: the credit cap of 15).", "voices": {}, "lines": lines_ja},
          open("tools/trailer/scream_v12_ja.json", "w", encoding="utf8", newline="\n"), indent=1, ensure_ascii=False)
print(len(lines_ja), "Japanese lines,", sum(l["takes"] for l in lines_ja), "takes")

# Round JA2 (the first 14: every take but two screamed an "aaah" straight into the line, the speech-to-text reading 全機
# as チェンジ / 天智 / 電気): lighter tags (no "screaming", which buys the warm-up yell), and the line in kana as well, so
# "zenki" is said plainly before the held vowel tears. -> tools/trailer/scream_v12_ja2.json
JA2_TAGS = {"s": "[shouting] [furious] [battle cry]", "k": "[shouting at full force] [commanding]"}
JA2 = [  # (key, id suffix, tags, say, takes)
    ("ace", "ute_s", "s", "全機、撃てぇぇぇーーっ！", 6),
    ("ace", "ute_k", "k", "ぜんきっ！ うてぇぇぇぇーーっ！", 6),
    ("ace", "shageki_s", "s", "全機、射撃開始ーーっ！", 3),
    ("hq", "ute_k", "k", "ぜんきっ！ うてぇぇぇぇーーっ！", 4),
    ("ln", "ute_k", "k", "ぜんきっ！ うてぇぇぇぇーーっ！", 4),
]
lines_ja2 = []
for key, sfx, tg, say, n in JA2:
    _, who, voice, p = cast[key]
    lines_ja2.append({"id": "scream12ja2_%s_%s" % (key, sfx), "who": who, "voice": voice, "chain": "clean", "lang": "ja",
                      "settings": {"stability": 0.0, "similarity_boost": 0.7}, "tags": JA2_TAGS[tg], "say": say, "ja": say,
                      "takes": n})
json.dump({"_doc": "Trailer v12 drop scream in Japanese, round 2 (scream_v12_build.py; docs/trailer_plan_v12.md).",
           "voices": {}, "lines": lines_ja2},
          open("tools/trailer/scream_v12_ja2.json", "w", encoding="utf8", newline="\n"), indent=1, ensure_ascii=False)
print(len(lines_ja2), "Japanese round 2 lines,", sum(l["takes"] for l in lines_ja2), "takes")

# v13 (the Developer: the drop's cry with a FEMALE voice, as aggressive): the female cast in Japanese, round 2's best
# writing (kana, [shouting at full force]) and a fiercer one, 3 takes each. -> tools/trailer/scream_v13_ja.json
FEM = [("ku", "Capt. Kurenai", "Matilda"), ("s1", "1st Lt. Tachibana (Hotaru-1)", "Tachibana (Designed)"),
       ("z1", "Kagari (Zero-1)", "Bella"), ("z2", "Tsukikage (Zero-2)", "Jessica"), ("z3", "Hayabusa (Zero-3)", "Laura")]
W13 = {"k": ("[shouting at full force] [commanding]", "ぜんきっ！ うてぇぇぇぇーーっ！"),
       "f": ("[shouting at full force] [furious] [voice cracking]", "ぜんきっ！ うてぇぇぇぇぇーーーっ！")}
lines13 = []
for key, who, voice in FEM:
    for w, (tags, say) in W13.items():
        lines13.append({"id": "scream13_%s_%s" % (key, w), "who": who, "voice": voice, "chain": "clean", "lang": "ja",
                        "settings": {"stability": 0.0, "similarity_boost": 0.7}, "tags": tags, "say": say, "ja": say})
json.dump({"_doc": "Trailer v13 drop scream, a female voice, in Japanese (scream_v12_build.py; docs/trailer_plan_v13.md).",
           "voices": {}, "lines": lines13},
          open("tools/trailer/scream_v13_ja.json", "w", encoding="utf8", newline="\n"), indent=1, ensure_ascii=False)
print(len(lines13), "v13 female lines")

# v13 round 2 (round 1's 30 all scored 2-4 alone: "clean anime heroine bark"): fiercer writings for the four with the
# best takes: the kanji line with [shouting] [furious] [battle cry] (Ace's v12 round 2 writing), and a screamed kana
# one (its warm-up yell trimmed as before). -> tools/trailer/scream_v13b_ja.json
W13B = {"s": ("[shouting] [furious] [battle cry]", "全機、撃てぇぇぇーーっ！"),
        "r": ("[screaming at the top of her lungs, voice tearing] [desperate]", "ぜんきっ！ うてぇぇぇぇぇーーーっ！")}
lines13b = []
for key, who, voice in FEM:
    if key == "z3":
        continue
    for w, (tags, say) in W13B.items():
        lines13b.append({"id": "scream13b_%s_%s" % (key, w), "who": who, "voice": voice, "chain": "clean", "lang": "ja",
                         "settings": {"stability": 0.0, "similarity_boost": 0.7}, "tags": tags, "say": say, "ja": say})
json.dump({"_doc": "Trailer v13 drop scream, a female voice, round 2 (scream_v12_build.py; docs/trailer_plan_v13.md).",
           "voices": {}, "lines": lines13b},
          open("tools/trailer/scream_v13b_ja.json", "w", encoding="utf8", newline="\n"), indent=1, ensure_ascii=False)
print(len(lines13b), "v13 female round 2 lines")
