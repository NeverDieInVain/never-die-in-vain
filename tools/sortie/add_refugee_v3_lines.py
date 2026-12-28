#!/usr/bin/env python3
"""REFUGEE v3 + the new strains' lines, merged IN PLACE (additive) into the data files:
the st_rf_* / st_sx_* lines, the RC speaker, Kuze's sx_b_* briefing pieces and the generated pilots' stand-ins
written in tools/sortie/gen_refugee_lines.py (the source of their words), and nothing else.

Why not just re-run gen_refugee_lines.py: the data has had hand edits since (tags, takes, says re-spelt by the QC
passes) that the generator would undo. This takes only the ids listed below from it.

  python tools/sortie/add_refugee_v3_lines.py
"""
import json
import os
import sys
from collections import OrderedDict

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gen_refugee_lines as G  # noqa: E402

ROOT = G.ROOT
V3_LINES = ["st_rf_cp_regroup", "st_rf_cp_regroup_b", "st_rf_cp_again", "st_rf_cp_lz_window", "st_rf_cp_lz_ships", "st_rf_cp_lz_gone", "st_rf_cp_dd",
            "st_rf_cp_dd_dead", "st_rf_cp_relief", "st_rf_cp_hl", "st_rf_ev_lull", "st_rf_ev_dd_in", "st_rf_ev_ship_hit", "st_rf_ev_ship_burn",
            "st_rf_rc_coming", "st_rf_rc_in", "st_rf_rc_heavy", "st_rf_rc_lost", "st_rf_01_lull", "st_rf_01_dd", "st_rf_02_relief", "st_rf_03_dd_town",
            "st_sx_cp_hl_spot", "st_sx_cp_hl_dead", "st_sx_cp_fort_spot", "st_sx_cp_fort_dead", "st_sx_01_hl", "st_sx_01_fort"]
V3_SPEAKERS = ["RC"]
V3_BRIEF = ["sx_b_heavy", "sx_b_heavy_ships", "sx_b_fort"]
V3_MAP = ["st_rf_01_lull", "st_rf_01_dd", "st_rf_02_relief", "st_rf_03_dd_town", "st_sx_01_hl", "st_sx_01_fort"]


def load(p):
    raw = open(p, encoding="utf-8").read()
    return raw, json.loads(raw, object_pairs_hook=OrderedDict)


def dump(p, raw, d, indent):
    nl = "\r\n" if "\r\n" in raw else "\n"
    txt = json.dumps(d, ensure_ascii=False, indent=indent) + "\n"
    with open(p, "w", encoding="utf-8", newline="") as f:
        f.write(txt.replace("\n", nl))


def indent_of(raw):
    for ln in raw.splitlines()[1:]:
        if ln.strip():
            return len(ln) - len(ln.lstrip(" "))
    return 1


def insert_text(p, obj_key, entries, indent, step):
    """Text-level: put the entries (k -> value) first in the object "<obj_key>": { at that indent (the rest of the
    file's hand formatting untouched); an entry already there (by key) is left alone."""
    raw = open(p, encoding="utf-8", newline="").read()
    nl = "\r\n" if "\r\n" in raw else "\n"
    d = json.loads(raw)
    head = " " * indent + json.dumps(obj_key) + ": {" + nl
    i = raw.index(head) + len(head)
    path = obj_key
    have = d[path] if path in d else {}
    add = []
    for k, v in entries.items():
        if k in have:
            continue
        body = json.dumps(v, ensure_ascii=False, indent=step).replace("\n", nl + " " * (indent + step))
        add.append(" " * (indent + step) + json.dumps(k) + ": " + body + "," + nl)
    txt = raw[:i] + "".join(add) + raw[i:]
    json.loads(txt)
    with open(p, "w", encoding="utf-8", newline="") as f:
        f.write(txt)
    return len(add)


def main():
    p = os.path.join(ROOT, "data", "radio_lines_refugee.json")
    raw, d = load(p)
    for k in V3_LINES:
        d["lines"][k] = G.LINES[k]
    dump(p, raw, d, indent_of(raw))
    insert_text(os.path.join(ROOT, "data", "radio_lines.json"), "speakers", {k: G.SPEAKERS[k] for k in V3_SPEAKERS}, 2, 2)
    p = os.path.join(ROOT, "data", "briefing_lines.json")
    raw, d = load(p)
    have = {ln["id"]: i for i, ln in enumerate(d["lines"])}
    for k in V3_BRIEF:
        if k in have:
            d["lines"][have[k]] = G.BRIEF[k]
        else:
            d["lines"].append(G.BRIEF[k])
    dump(p, raw, d, indent_of(raw))
    insert_text(os.path.join(ROOT, "data", "pilot_pool.json"), "map", {k: G.MAP[k] for k in V3_MAP}, 1, 1)
    print("merged %d lines, %d speakers, %d briefing pieces, %d stand-ins" % (len(V3_LINES), len(V3_SPEAKERS), len(V3_BRIEF), len(V3_MAP)))


if __name__ == "__main__":
    main()
