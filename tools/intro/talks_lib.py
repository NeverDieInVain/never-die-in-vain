# The intro's talk builder (shared by tools/intro/talks_*.py).
import json, os, re
OUT = "data/intro"

SPEAKERS = {
    "kurenai": {"name": "CAPT. KURENAI", "portrait": "kurenai", "accent": "#d06a8a"},
    "yashiro": {"name": "1ST LT. YASHIRO", "portrait": "yashiro", "accent": "#e0b070"},
    "kagari": {"name": "KAGARI", "portrait": "01", "accent": "#e05a5a"},
    "tsukikage": {"name": "TSUKIKAGE", "portrait": "02", "accent": "#a8b8e8"},
    "hayabusa": {"name": "HAYABUSA", "portrait": "03", "accent": "#f0a040"},
    "shirasagi": {"name": "SHIRASAGI", "portrait": "shirasagi", "accent": "#c8c8f0"},
    "kogarashi": {"name": "KOGARASHI", "portrait": "kogarashi", "accent": "#e07040"},
    "ibuki": {"name": "IBUKI", "portrait": "ibuki", "accent": "#c09060"},
    "shigure": {"name": "SHIGURE", "portrait": "shigure", "accent": "#b0a0e0"},
    "mum": {"name": "MUM", "portrait": "mum", "accent": "#e8c890"},
    "dad": {"name": "DAD", "portrait": "dad", "accent": "#8fb4e8"},
    "sib": {"name": "{sibname}", "portrait": "{sib}", "accent": "#ffb0c0"},
    "driver": {"name": "CORPORAL", "portrait": "driver", "accent": "#b8c070"},
    "radio": {"name": "RADIO", "portrait": "", "accent": "#9a9a9a"},
}


# Military times and room numbers as they're read aloud; （stage notes） aren't spoken.
READ = {"一四〇〇": "ひとよんまるまる", "一四〇五": "ひとよんまるご", "一三五〇": "ひとさんごーまる", "〇七〇〇": "まるななまるまる",
        "二〇〇〇": "ふたまるまるまる", "〇三": "まるさん", "〇四": "まるよん"}


def spoken(ja):
    t = re.sub(r"（[^）]*）", "", ja).strip()
    for k in sorted(READ, key=len, reverse=True):
        t = t.replace(k, READ[k])
    return t


def build(name, lines, counter=None):
    n = counter if counter is not None else [0]
    out = []
    for ln in lines:
        if ln[0] == "*":
            out.append({"stage": ln[1]})
        elif ln[0] == "?":
            opts = []
            for o in ln[1]:
                opts.append({"en": o[0], "ja": o[1], "then": build(name, o[2], n)})
            out.append({"choice": opts})
        else:
            n[0] += 1
            d = {"who": ln[0], "en": ln[1], "ja": ln[2]}
            sy = spoken(ln[2])
            if sy != ln[2]:
                d["say"] = sy  # (what the voice reads: military times as spoken, no stage notes)
            if ln[0] not in ("radio_text",):
                d["vo"] = "in_%s_%02d" % (name, n[0])
            out.append(d)
    return out


def write(name, lines, doc=""):
    d = {"_doc": doc or "The intro (scripts/intro.gd): %s. Speakers: data/intro/speakers.json." % name, "lines": build(name, lines)}
    json.dump(d, open("%s/%s.json" % (OUT, name), "w", encoding="utf-8"), ensure_ascii=False, indent=1)


